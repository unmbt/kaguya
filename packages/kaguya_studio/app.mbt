///|
fn wrap_page_scroll(
  toc_ctrl : @chrome.TocScrollController,
  page : @ui_dsl.Node,
) -> @ui_dsl.Node {
  let scroll_y = @ui_reactive.use_signal((0.0 : Float))
  let sc = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
      @ui_dsl.pad(24.0),
    ]),
    test_id="doc-content-scroll",
    children=[page],
  )
  @chrome.bind_toc_scroll_container(toc_ctrl, sc, on_scroll_y=fn(sy) {
    scroll_y.set(sy)
  })
  let back_top_btn = @ui_widgets.back_top(
    scroll_y,
    visibility_height=240.0,
    right=26.0,
    bottom=84.0,
    test_id="studio-back-top",
    on_click=fn() {
      @ui_protocol.scroll_to(sc.id(), 0.0, 0.0, smooth=true)
      scroll_y.set((0.0 : Float))
    },
  )
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
    ]),
    children=[sc, back_top_btn],
  )
}

///|
fn resolve_doc_page(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  match @docs_core.render_core_doc(ctx, slug) {
    Some(pair) => pair
    None =>
      match @docs_visual.render_visual_doc(ctx, slug) {
        Some(pair) => pair
        None =>
          match @docs_core.render_core_doc(ctx, "introduction") {
            Some(pair) => pair
            None => (@ui_dsl.column(children=[]), [])
          }
      }
  }
}

///|
fn resolve_component_page(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  match @comp_inputs.render_general_input_component(ctx, slug) {
    Some(pair) => pair
    None =>
      match @comp_display.render_display_nav_feedback_component(ctx, slug) {
        Some(pair) => pair
        None =>
          match @comp_inputs.render_general_input_component(ctx, "button") {
            Some(pair) => pair
            None => (@ui_dsl.column(children=[]), [])
          }
      }
  }
}

///|
fn render_section_shell(
  ctx : @core.StudioContext,
  groups : Array[@core.NavGroup],
  extract_slug : (@core.StudioRoute) -> String?,
  resolve_page : (@core.StudioContext, String) -> (
    @ui_dsl.Node,
    Array[(String, String)],
  ),
) -> @ui_dsl.Node {
  let toc_sig : @ui_reactive.Signal[Array[(String, String)]] = @ui_reactive.use_signal([],
  )
  let toc_ctrl = @chrome.TocScrollController::new(toc_sig)
  let slug_rank : Map[String, Int32] = Map([])
  let mut rank_seq : Int32 = 0
  for group in groups {
    for item in group.items {
      slug_rank[item.slug] = rank_seq
      rank_seq = rank_seq + 1
    }
  }
  let last_slug : Ref[String?] = Ref(None)
  let content = @ui_router.nested_outlet(
    ctx.router,
    match_branch=fn(route) {
      match extract_slug(route) {
        Some(slug) => {
          last_slug.val = Some(slug)
          Some(slug)
        }
        None => last_slug.val
      }
    },
    order=fn(slug) { slug_rank.get(slug).unwrap_or(0) },
    slide_axis=@ui_router.SlideAxis::Vertical,
    slide_distance=48.0,
    enter_transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.30,
      bounce=0.04,
    ),
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=220.0,
      easing=@ui_protocol.Easing::EaseOut,
    ),
    render=fn(slug) {
      @chrome.with_toc_controller(toc_ctrl, fn() {
        let build_locale_page = fn() {
          let (node, toc) = resolve_page(ctx, slug)
          @ui_reactive.untracked(fn() { toc_sig.set(toc) })
          wrap_page_scroll(toc_ctrl, node)
        }
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h_fill(),
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.shrinkable(),
          ]),
          test_id="doc-page-frame-\{slug}",
          children=[
            @ui_dsl.show(
              fn() { ctx.is_zh() },
              fallback=build_locale_page,
              build_locale_page,
            ),
          ],
        )
      })
    },
  )
  @chrome.doc_layout_shell(ctx, groups, toc_sig, toc_ctrl~, content)
}

///|
fn render_docs_section(ctx : @core.StudioContext) -> @ui_dsl.Node {
  render_section_shell(
    ctx,
    @core.doc_nav_groups(),
    fn(r) {
      match r {
        @core.StudioRoute::Doc(slug) => Some(slug)
        _ => None
      }
    },
    resolve_doc_page,
  )
}

///|
fn render_components_section(ctx : @core.StudioContext) -> @ui_dsl.Node {
  render_section_shell(
    ctx,
    @core.component_nav_groups(),
    fn(r) {
      match r {
        @core.StudioRoute::Component(slug) => Some(slug)
        _ => None
      }
    },
    resolve_component_page,
  )
}

///|
fn render_labs_section(ctx : @core.StudioContext) -> @ui_dsl.Node {
  render_section_shell(
    ctx,
    @core.lab_nav_groups(),
    fn(r) {
      match r {
        @core.StudioRoute::Lab(slug) => Some(slug)
        _ => None
      }
    },
    fn(c, slug) { @labs.render_lab(c, slug) },
  )
}

///|
fn bind_global_shortcuts(
  root : @ui_dsl.Node,
  ctx : @core.StudioContext,
) -> Unit {
  let hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        ..
      ) => {
        let has_cmd = (modifiers & @ui_protocol.KEY_MOD_CTRL) != b'\x00' ||
          (modifiers & @ui_protocol.KEY_MOD_META) != b'\x00'
        // Ctrl+K / Cmd+K toggles global documentation & component search
        if has_cmd && (key_code == 75U || key_code == 107U) {
          ctx.search_open.update(fn(v) { !v })
        } else if key_code == @ui_protocol.KEY_ESCAPE {
          if !ctx.splash_done.peek() {
            ctx.splash_done.set(true)
          } else if ctx.search_open.peek() {
            ctx.search_open.set(false)
          } else if ctx.theme_drawer_open.peek() {
            ctx.theme_drawer_open.set(false)
          }
        }
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(root.id(), @ui_protocol.EventKind::KeyDown, hid)
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
}

///|
/// Build the complete Kaguya Studio application (100% pure MoonBit, dual-target),
/// returning both the root UI `@ui_dsl.Node` and the live `@core.StudioContext`
/// (including `ctx.mcp.server` for single-binary `--mcp-stdio` / IPC control).
pub fn studio_app(
  initial_route~ : @core.StudioRoute = @core.StudioRoute::Home,
  initial_pref~ : @ui_dsl.ThemePreference = @ui_dsl.ThemePreference::System,
  system_dark~ : Bool = true,
  skip_splash~ : Bool = false,
  initial_locale~ : String = "zh-CN",
) -> (@ui_dsl.Node, @core.StudioContext) {
  let ctx = @core.StudioContext::new(
    initial_route~,
    initial_pref~,
    system_dark~,
    skip_splash~,
    initial_locale~,
  )
  let root = @core.provide_studio(ctx, fn() {
    let shell_style = @ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ])
    let body_wrap_style = @ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.min_height(@ui_protocol.Size::Px(0.0)),
    ])
    let outlet = @ui_router.keyed_outlet(
      ctx.router,
      key=fn(r) { r.section() },
      order=fn(sec) {
        match sec {
          "home" => 0
          "docs" => 1
          "components" => 2
          "labs" => 3
          _ => 0
        }
      },
      slide_distance=56.0,
      enter_transition=@ui_protocol.Transition::spring_duration(
        duration_s=0.28,
        bounce=0.04,
      ),
      enter_ty=0.0,
      exit_transition=@ui_protocol.Transition::Tween(
        duration_ms=200.0,
        easing=@ui_protocol.Easing::EaseOut,
      ),
      exit_ty=0.0,
      render=fn(section) {
        match section {
          "docs" => render_docs_section(ctx)
          "components" => render_components_section(ctx)
          "labs" => render_labs_section(ctx)
          _ => @home.home_page(ctx)
        }
      },
    )
    let app_shell = @ui_dsl.column(
      style=shell_style,
      test_id="kaguya-studio-root",
      children=[
        @chrome.site_header(ctx),
        @ui_dsl.column(style=body_wrap_style, test_id="studio-viewport", children=[
          outlet,
        ]),
        @chrome.search_modal(ctx),
        @chrome.theme_editor_overlay(ctx),
        @ui_widgets.loading_bar_host(
          ctx.loading_bar,
          fixed=true,
          top_offset=0.0,
          height=2.5,
          z_index=950,
          test_id="studio-loading-bar",
        ),
        @ui_widgets.message_host(
          ctx.messages,
          top_offset=72.0,
          test_id="studio-message-host",
        ),
        @ui_widgets.toast_host(
          ctx.toast,
          placement=@ui_widgets.ToastPlacement::TopRight,
          top_offset=72.0,
          test_id="studio-toast-host",
        ),
        @home.splash_overlay(ctx),
      ],
    )
    bind_global_shortcuts(app_shell, ctx)
    app_shell
  })
  (root, ctx)
}

///|
/// Convenience wrapper returning only the root `@ui_dsl.Node`.
pub fn studio_app_node(
  initial_route~ : @core.StudioRoute = @core.StudioRoute::Home,
  initial_pref~ : @ui_dsl.ThemePreference = @ui_dsl.ThemePreference::System,
  system_dark~ : Bool = true,
  skip_splash~ : Bool = false,
  initial_locale~ : String = "zh-CN",
) -> @ui_dsl.Node {
  let (node, _) = studio_app(
    initial_route~,
    initial_pref~,
    system_dark~,
    skip_splash~,
    initial_locale~,
  )
  node
}
