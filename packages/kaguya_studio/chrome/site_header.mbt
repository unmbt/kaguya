///|
fn kaguya_brand_svg() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path d=\"M15.5 4.2A8 8 0 1 0 19.8 15.5A6.2 6.2 0 1 1 15.5 4.2Z\"/><path d=\"M16 4l1 2.4L19.4 7.4L17 8.4L16 10.8L15 8.4L12.6 7.4L15 6.4L16 4Z\"/></g></svg>"
}

///|
fn header_nav_tab(
  ctx : @core.StudioContext,
  router : @ui_router.Router[@core.StudioRoute],
  section_id : String,
  i18n_key : String,
  target : @core.StudioRoute,
  a11y_label : String,
  test_id : String,
  tab_rects : Map[String, @ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]],
) -> @ui_dsl.Node {
  let is_active = fn() -> Bool { router.current().section() == section_id }
  let hovered = @ui_reactive.use_signal(false)
  let tab_text_tr = @ui_protocol.Transition::Tween(
    duration_ms=260.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let label_node = themed_text_dyn(
    fn() { ctx.t(i18n_key) },
    size=13.0,
    weight=@ui_protocol.FontWeight::Medium,
    animate=tab_text_tr,
    color_fn=fn(t) {
      if is_active() {
        t.accent_primary
      } else {
        t.text_primary
      }
    },
    weight_fn=fn() {
      if is_active() {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      }
    },
  )
  // Reserve 2px bottom height so label aligns cleanly above the sliding underline inside `header-active-pill`.
  let indicator_spacer = @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.w(20.0), @ui_dsl.h(2.0)]),
  )
  let tab = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(8.0, 6.0),
      @ui_dsl.gap(3.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if hovered.get() && !is_active() {
          color_alpha(t.text_primary, b'\x0C')
        } else {
          transparent()
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id~,
    children=[label_node, indicator_spacer],
  )
  tab_rects[section_id] = @ui_dsl.use_node_rect(tab)
  let hov_hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        ..
      ) => hovered.set(true)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        ..
      ) => hovered.set(false)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    tab.id(),
    @ui_protocol.EventKind::PointerEnter,
    hov_hid,
  )
  @ui_protocol.emit_bind_event(
    tab.id(),
    @ui_protocol.EventKind::PointerLeave,
    hov_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hov_hid) })
  bind_clickable(
    tab,
    a11y_label,
    role=@ui_protocol.A11yRole::Tab,
    selected=is_active,
    fn() { ctx.navigate(target) },
  )
}

///|
fn header_action_button(
  label_fn : () -> String,
  a11y_label : String,
  test_id : String,
  on_click : () -> Unit,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let txt = themed_text_dyn(
    label_fn,
    size=13.5,
    weight=@ui_protocol.FontWeight::Regular,
    color_fn=fn(t) {
      if hovered.get() {
        t.accent_primary
      } else {
        t.text_primary
      }
    },
  )
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(4.0, 6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id~,
    children=[txt],
  )
  let hov_hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        ..
      ) => hovered.set(true)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        ..
      ) => hovered.set(false)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerEnter,
    hov_hid,
  )
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerLeave,
    hov_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hov_hid) })
  bind_clickable(btn, a11y_label, on_click)
}

///|
/// Top fixed navigation bar (`60px` height) modeled after Naive UI's official site header.
pub fn site_header(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let router : @ui_router.Router[@core.StudioRoute] = ctx.router
  let bp = @ui_dsl.use_window_breakpoint(compact_max=780.0, medium_max=1140.0)

  // Brand logo + title
  let logo_icon = @ui_svg.svg_icon(
    kaguya_brand_svg(),
    size=20.0,
    follow_theme=true,
    label="Kaguya Logo",
  )
  let logo_badge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(28.0),
      @ui_dsl.h(28.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        color_alpha(@ui_dsl.use_theme().accent_primary, b'\x28')
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[logo_icon],
  )
  let brand_title = themed_text(
    "Kaguya",
    size=16.0,
    weight=@ui_protocol.FontWeight::Bold,
    color_fn=fn(t) { t.text_primary },
  )
  let brand_btn = bind_clickable(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.gap(8.0),
        @ui_dsl.pad_xy(4.0, 4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      ]),
      test_id="header-logo",
      children=[logo_badge, brand_title],
    ),
    "Kaguya Home",
    fn() {
      if router.current_peek() == @core.StudioRoute::Home {
        let msg = @ui_reactive.untracked(fn() { ctx.t("header.already_home") })
        ctx.message(msg, variant=@ui_widgets.ToastVariant::Info)
      } else {
        ctx.navigate(@core.StudioRoute::Home)
      }
    },
  )

  // Primary 4-section navigation tabs with horizontal sliding active pill & underline
  let tab_rects : Map[String, @ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]] = Map([],
  )
  let hdr_pill_visible = @ui_reactive.use_signal(false)
  let hdr_pill_bar = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(20.0),
      @ui_dsl.h(2.0),
      @ui_dsl.radius(1.0),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
  )
  let hdr_active_pill = @ui_dsl.column(
    position=@ui_protocol.PositionMode::Absolute,
    top=0.0,
    left=0.0,
    z_index=0,
    width=@ui_protocol.Size::Px(0.0),
    height=@ui_protocol.Size::Px(0.0),
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_edge(@ui_protocol.Edge::only(bottom=6.0)),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::End),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.opacity_dyn(fn() {
        if hdr_pill_visible.get() {
          1.0
        } else {
          0.0
        }
      }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        color_alpha(@ui_dsl.use_theme().accent_primary, b'\x1C')
      }),
    ]),
    test_id="header-active-pill",
    children=[hdr_pill_bar],
  )
  let nav_tabs = @ui_dsl.row(
    position=@ui_protocol.PositionMode::Relative,
    gap=2.0,
    align=@ui_protocol.Align::Center,
    children=[
      hdr_active_pill,
      header_nav_tab(
        ctx,
        router,
        "home",
        "nav.home",
        @core.StudioRoute::Home,
        "Home",
        "nav-home",
        tab_rects,
      ),
      header_nav_tab(
        ctx,
        router,
        "docs",
        "nav.docs",
        @core.StudioRoute::Doc("introduction"),
        "Docs",
        "nav-docs",
        tab_rects,
      ),
      header_nav_tab(
        ctx,
        router,
        "components",
        "nav.components",
        @core.StudioRoute::Component("button"),
        "Components",
        "nav-components",
        tab_rects,
      ),
      header_nav_tab(
        ctx,
        router,
        "labs",
        "nav.labs",
        @core.StudioRoute::Lab("mcp-todo"),
        "Labs",
        "nav-labs",
        tab_rects,
      ),
    ],
  )
  let nav_host_rect = @ui_dsl.use_node_rect(nav_tabs)
  let hdr_pill_tr = @ui_protocol.Transition::spring_duration(
    duration_s=0.28,
    bounce=0.06,
  )
  let hdr_pill_init : Ref[Bool] = Ref(false)
  let _ = @ui_reactive.use_effect(fn() {
    let sec = router.current().section()
    let hr = nav_host_rect.get()
    match tab_rects.get(sec) {
      Some(rect_sig) => {
        let tr = rect_sig.get()
        if tr.width > (0.5 : Float) && tr.height > (0.5 : Float) {
          let rel_x = tr.x - hr.x
          let rel_y = tr.y - hr.y
          if !hdr_pill_init.val {
            hdr_pill_init.val = true
            @ui_protocol.emit_set_transition(
              hdr_active_pill.id(),
              0xFFFFU,
              @ui_protocol.Transition::Instant,
            )
          } else {
            @ui_protocol.emit_set_transition(
              hdr_active_pill.id(),
              0xFFFFU,
              hdr_pill_tr,
            )
          }
          @ui_protocol.emit_set_layout(hdr_active_pill.id(), {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Px(tr.width)),
            height: Some(@ui_protocol.Size::Px(tr.height)),
          })
          @ui_protocol.emit_set_transform(
            hdr_active_pill.id(),
            @ui_protocol.Transform2D::translate(rel_x, rel_y),
          )
          if !hdr_pill_visible.peek() {
            hdr_pill_visible.set(true)
          }
        }
      }
      None => ()
    }
  })

  let left_group = @ui_dsl.row(
    gap=10.0,
    flex_shrink=0.0,
    align=@ui_protocol.Align::Center,
    children=[brand_btn, nav_tabs],
  )

  // Middle subtle rounded search box trigger (shrinkable so it never overflows on narrow viewports)
  let search_text = themed_text_dyn(
    fn() {
      let compact = bp.get() == @ui_dsl.Breakpoint::Compact
      if ctx.is_zh() {
        if compact {
          "搜索"
        } else {
          "搜索...  Ctrl+K"
        }
      } else if compact {
        "Search"
      } else {
        "Search...  Ctrl+K"
      }
    },
    size=12.0,
    overflow=@ui_protocol.TextOverflow::Ellipsis,
    color_fn=fn(t) { t.text_secondary },
  )
  let search_btn = bind_clickable(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.shrinkable(),
        @ui_dsl.max_width(@ui_protocol.Size::Px(240.0)),
        @ui_dsl.pad_xy(10.0, 6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.clip_overflow(),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      test_id="header-search-btn",
      children=[search_text],
    ),
    "Search Documentation",
    fn() { ctx.search_open.set(true) },
  )

  // Right utility controls
  let lang_btn = header_action_button(
    fn() { if ctx.is_zh() { "English" } else { "中文" } },
    "Toggle Language",
    "header-lang-btn",
    fn() { ctx.toggle_locale() },
  )

  let theme_btn = header_action_button(
    fn() {
      match ctx.theme_pref.get() {
        @ui_dsl.ThemePreference::System => ctx.t("theme.system")
        @ui_dsl.ThemePreference::Light => ctx.t("theme.light")
        @ui_dsl.ThemePreference::Dark => ctx.t("theme.dark")
      }
    },
    "Cycle Theme Preference",
    "header-theme-btn",
    fn() { ctx.cycle_theme_pref() },
  )

  let secondary_controls = @ui_dsl.show(
    fn() { bp.get() != @ui_dsl.Breakpoint::Compact },
    fn() {
      let github_btn = header_action_button(
        fn() { "GitHub" },
        "Open GitHub Repository",
        "header-github-btn",
        fn() {
          if @platform_shell.open_external_url(@core.KAGUYA_GITHUB_URL) {
            ctx.message(
              "Opened GitHub",
              variant=@ui_widgets.ToastVariant::Success,
            )
          } else {
            @ui_protocol.clipboard_set_text(@core.KAGUYA_GITHUB_URL)
            ctx.message(
              "GitHub URL copied",
              variant=@ui_widgets.ToastVariant::Info,
            )
          }
        },
      )
      let version_txt = themed_text(
        @core.KAGUYA_VERSION,
        size=13.5,
        weight=@ui_protocol.FontWeight::Regular,
        color_fn=fn(t) { t.text_primary },
        test_id="header-version",
      )
      @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
        github_btn, version_txt,
      ])
    },
  )

  let right_group = @ui_dsl.row(
    gap=16.0,
    flex_shrink=0.0,
    align=@ui_protocol.Align::Center,
    children=[lang_btn, theme_btn, secondary_controls],
  )

  let bar = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(59.0),
      @ui_dsl.pad_xy(16.0, 0.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[left_group, search_btn, right_group],
  )

  let bottom_border = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(1.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(60.0),
      @ui_dsl.flex_shrink(0.0),
    ]),
    test_id="site-header",
    children=[bar, bottom_border],
  )
}
