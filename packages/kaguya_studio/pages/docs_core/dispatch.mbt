///|
fn bi(zh : Bool, zh_s : String, en_s : String) -> String {
  if zh {
    zh_s
  } else {
    en_s
  }
}

///|
fn bi_view(
  ctx : @core.StudioContext,
  render : (Bool) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { ctx.is_zh() }, fallback=fn() { render(false) }, fn() {
    render(true)
  })
}

///|
fn color_alpha(c : @ui_protocol.Color, alpha : Byte) -> @ui_protocol.Color {
  { ..c, a: alpha, }
}

///|
fn resolve_doc_text_color(
  t : @ui_dsl.ThemeTokens,
  muted : Bool,
  accent : Bool,
  on_accent : Bool,
) -> @ui_protocol.Color {
  if on_accent {
    t.text_on_accent
  } else if accent {
    t.accent_primary
  } else if muted {
    t.text_secondary
  } else {
    t.text_primary
  }
}

///|
fn doc_text(
  content : String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  accent~ : Bool = false,
  on_accent~ : Bool = false,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=resolve_doc_text_color(t0, muted, accent, on_accent),
    align~,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    {
      font_size: size,
      weight,
      color: resolve_doc_text_color(
        @ui_dsl.use_theme(),
        muted,
        accent,
        on_accent,
      ),
      align,
      monospace: false,
    }
  })
  node
}

///|
fn doc_text_dyn(
  content : () -> String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  accent~ : Bool = false,
  on_accent~ : Bool = false,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=resolve_doc_text_color(t0, muted, accent, on_accent),
    align~,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    {
      font_size: size,
      weight,
      color: resolve_doc_text_color(
        @ui_dsl.use_theme(),
        muted,
        accent,
        on_accent,
      ),
      align,
      monospace: false,
    }
  })
  node
}

///|
fn metric_chip(
  label : () -> String,
  accent~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(10.0, 5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if accent {
          color_alpha(t.accent_primary, b'\x22')
        } else {
          t.bg_surface_secondary
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if accent {
          (1.0, color_alpha(t.accent_primary, b'\x66'))
        } else {
          (1.0, t.border_subtle)
        }
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?,
    children=[
      doc_text_dyn(
        label,
        size=12.5,
        weight=@ui_protocol.FontWeight::SemiBold,
        accent~,
      ),
    ],
  )
}

///|
fn bind_chip_click(
  node : @ui_dsl.Node,
  a11y_label : String,
  selected : () -> Bool,
  on_click : () -> Unit,
) -> @ui_dsl.Node {
  let _ = @ui_reactive.use_effect(fn() {
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if selected() {
      bits = bits | @ui_protocol.A11Y_STATE_SELECTED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(a11y_label),
      state_bits: Some(bits),
    })
  })
  let hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        on_click()
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ENTER ||
        key_code == @ui_protocol.KEY_SPACE => on_click()
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::Click, hid)
  @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::KeyDown, hid)
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  node
}

///|
fn toggle_chip(
  label : String,
  is_active : () -> Bool,
  test_id? : String,
  on_click~ : () -> Unit,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let active0 = @ui_reactive.untracked(is_active)
  let txt = @ui_dsl.text(
    label,
    size=12.5,
    weight=@ui_protocol.FontWeight::Medium,
    color=if active0 { t0.text_on_accent } else { t0.text_primary },
    animate=@ui_protocol.Transition::snappy(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    let active = is_active()
    {
      font_size: 12.5,
      weight: if active {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      },
      color: if active {
        t.text_on_accent
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(10.0, 6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active() {
          t.accent_primary
        } else {
          t.bg_surface_secondary
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active() {
          (1.0, t.accent_primary)
        } else {
          (1.0, t.border_subtle)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id?,
    children=[txt],
  )
  bind_chip_click(box, label, is_active, on_click)
}

///|
/// Render one of the 6 foundational framework documentation pages by slug,
/// returning `(page_node, toc_items)` or `None` if `slug` is not handled here.
pub fn render_core_doc(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)])? {
  match slug {
    "introduction" => Some(render_introduction_doc(ctx))
    "getting-started" => Some(render_getting_started_doc(ctx))
    "reactivity" => Some(render_reactivity_doc(ctx))
    "router" => Some(render_router_doc(ctx))
    "store" => Some(render_store_doc(ctx))
    "layout-style" => Some(render_layout_style_doc(ctx))
    _ => None
  }
}
