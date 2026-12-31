///|
/// Visual hierarchy variants for standard button widgets.
#derive(Eq, Debug)
pub(all) enum ButtonVariant {
  Primary
  Secondary
  Ghost
  Danger
}

///|
fn widget_color_alpha(
  c : @ui_protocol.Color,
  alpha : Double,
) -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(c.r.to_int(), c.g.to_int(), c.b.to_int(), alpha)
}

///|
fn widget_brighten_color(
  c : @ui_protocol.Color,
  delta : Int32,
) -> @ui_protocol.Color {
  let clamp = fn(v : Int32) -> Int32 {
    if v < 0 {
      0
    } else if v > 255 {
      255
    } else {
      v
    }
  }
  @ui_protocol.Color::rgb(
    clamp(c.r.to_int() + delta),
    clamp(c.g.to_int() + delta),
    clamp(c.b.to_int() + delta),
  )
}

///|
/// Attach a 120Hz render-thread radial click-ripple overlay to `node` (enabling `clip_overflow`).
/// Returns a trigger callback `(local_x, local_y) -> Unit` that drives the expanding ripple
/// purely on the render thread with zero timers and zero reactive signal mutations.
pub fn attach_click_ripple(
  node : @ui_dsl.Node,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color = fn(t) {
    @ui_protocol.Color::rgba(
      t.text_on_accent.r.to_int(),
      t.text_on_accent.g.to_int(),
      t.text_on_accent.b.to_int(),
      0.36,
    )
  },
) -> (Float, Float) -> Unit {
  @ui_protocol.emit_set_visual(node.id(), {
    ..@ui_protocol.VisualStyle::empty(),
    clip_overflow: Some(true),
  })
  let t0 = @ui_dsl.use_theme_peek()
  let ripple_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(ripple_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(ripple_id, {
    ..@ui_protocol.LayoutStyle::empty(),
    position: Some(@ui_protocol.PositionMode::Absolute),
    left: Some((0.0 : Float)),
    top: Some((0.0 : Float)),
    width: Some(@ui_protocol.Size::Px(40.0)),
    height: Some(@ui_protocol.Size::Px(40.0)),
  })
  @ui_protocol.emit_set_visual(ripple_id, {
    ..@ui_protocol.VisualStyle::empty(),
    bg_color: Some(color_fn(t0)),
    radius: Some((999.0 : Float)),
    opacity: Some((0.0 : Float)),
    pointer_events_none: Some(true),
  })
  @ui_protocol.emit_set_transform(
    ripple_id,
    @ui_protocol.Transform2D::scale(0.25, 0.25),
  )
  @ui_protocol.emit_insert_child(node.id(), ripple_id)
  let ripple = @ui_dsl.node_from_id(ripple_id)
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_visual_style(ripple, fn() {
      let t = @ui_dsl.use_theme()
      { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(color_fn(t)), }
    })
  }
  fn(local_x : Float, local_y : Float) -> Unit {
    @ui_protocol.emit_set_transition(
      ripple_id,
      0xFFFFU,
      @ui_protocol.Transition::Instant,
    )
    @ui_protocol.emit_set_layout(ripple_id, {
      ..@ui_protocol.LayoutStyle::empty(),
      left: Some(local_x - (20.0 : Float)),
      top: Some(local_y - (20.0 : Float)),
    })
    @ui_protocol.emit_set_visual(ripple_id, {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((1.0 : Float)),
    })
    @ui_protocol.emit_set_transform(
      ripple_id,
      @ui_protocol.Transform2D::scale(0.25, 0.25),
    )
    @ui_protocol.emit_set_transition(
      ripple_id,
      0xFFFFU,
      @ui_protocol.Transition::Tween(
        duration_ms=440.0,
        easing=@ui_protocol.Easing::EaseOut,
      ),
    )
    @ui_protocol.emit_set_visual(ripple_id, {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((0.0 : Float)),
    })
    @ui_protocol.emit_set_transform(
      ripple_id,
      @ui_protocol.Transform2D::scale(3.6, 3.6),
    )
  }
}

///|
/// Standard clickable button widget emitting a styled container, 120Hz tactile feedback
/// (Naive UI outward border wave for `Primary`/`Danger`; internal radial water ripple for
/// `Secondary`/`Ghost`), smooth hover transitions, reactive `disabled_when`, and accessible
/// click/keyboard handler.
/// Pass `destructive=true` for irreversible actions so Agent automation enforces
/// two-phase confirmation (`CONFIRM_REQUIRED` + one-time `confirm_token`).
pub fn button(
  label : String,
  variant~ : ButtonVariant = Primary,
  disabled~ : Bool = false,
  disabled_when? : () -> Bool,
  destructive~ : Bool = false,
  test_id? : String,
  on_click~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let initial_theme = @ui_dsl.use_theme_peek()
  let theme_sig_opt = @ui_dsl.use_theme_signal()
  let hovered = @ui_reactive.use_signal(false)
  let is_disabled = fn() -> Bool {
    if disabled {
      true
    } else {
      match disabled_when {
        Some(f) => f()
        None => false
      }
    }
  }
  let is_disabled_peek = fn() -> Bool {
    if disabled {
      true
    } else {
      match disabled_when {
        Some(f) => @ui_reactive.untracked(f)
        None => false
      }
    }
  }
  let init_disabled = is_disabled_peek()
  let btn_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let resolve_bg = fn(
    t : @ui_dsl.ThemeTokens,
    is_hov : Bool,
  ) -> @ui_protocol.Color? {
    match variant {
      Primary => Some(if is_hov { t.accent_hover } else { t.accent_primary })
      Secondary => Some(t.bg_surface_secondary)
      Ghost =>
        Some(
          if is_hov {
            widget_color_alpha(t.text_primary, 0.08)
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          },
        )
      Danger =>
        Some(
          if is_hov {
            widget_brighten_color(t.danger, 18)
          } else {
            t.danger
          },
        )
    }
  }
  let resolve_fg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Primary | Danger => t.text_on_accent
      Secondary | Ghost => t.text_primary
    }
  }
  let resolve_border = fn(
    t : @ui_dsl.ThemeTokens,
    is_hov : Bool,
  ) -> (Float, @ui_protocol.Color) {
    match variant {
      Primary =>
        ((1.0 : Float), if is_hov { t.accent_hover } else { t.accent_primary })
      Secondary =>
        ((1.0 : Float), if is_hov { t.accent_primary } else { t.border_subtle })
      Danger =>
        (
          (1.0 : Float),
          if is_hov {
            widget_brighten_color(t.danger, 18)
          } else {
            t.danger
          },
        )
      Ghost => ((0.0 : Float), @ui_protocol.Color::rgba(0, 0, 0, 0.0))
    }
  }
  let (bw0, bc0) = resolve_border(initial_theme, false)
  let label_node = @ui_dsl.text(
    label,
    size=14.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=resolve_fg(initial_theme),
    animate=@ui_dsl.theme_transition(),
  )
  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if init_disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=16.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg?=resolve_bg(initial_theme, false),
    radius=initial_theme.radius_md,
    border_width=bw0,
    border_color=bc0,
    opacity?=if init_disabled { Some((0.5 : Float)) } else { None },
    animate=btn_transition,
    test_id?,
    children=[label_node],
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let dis = is_disabled()
    let hov = !dis && hovered.get()
    let (bw, bc) = resolve_border(t, hov)
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: resolve_bg(t, hov),
      radius: Some(t.radius_md),
      border_width: Some(bw),
      border_color: Some(bc),
      opacity: Some(if dis { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if dis {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_text_style(label_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 14.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: resolve_fg(t),
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
  }
  let emit_btn_semantics = fn(dis : Bool) {
    let mut state = @ui_protocol.A11Y_STATE_FOCUSABLE
    if dis {
      state = state | @ui_protocol.A11Y_STATE_DISABLED
    }
    if destructive {
      state = state | @ui_protocol.A11Y_STATE_DESTRUCTIVE
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(label),
      state_bits: Some(state),
    })
  }
  match disabled_when {
    Some(_) => {
      let _ = @ui_reactive.use_effect(fn() { emit_btn_semantics(is_disabled()) })
    }
    None => emit_btn_semantics(disabled)
  }
  if !disabled {
    let trigger_feedback : (Float, Float) -> Unit = match variant {
      Primary | Danger =>
        fn(_local_x : Float, _local_y : Float) -> Unit {
          let t = match theme_sig_opt {
            Some(sig) => sig.peek()
            None => initial_theme
          }
          let wave_color = match variant {
            Danger => t.danger
            _ => t.accent_primary
          }
          let is_dark = t.bg_canvas.r.to_int() +
            t.bg_canvas.g.to_int() +
            t.bg_canvas.b.to_int() <
            384
          let wave_alpha = if is_dark { 0.82 } else { 0.65 }
          @ui_protocol.emit_set_transition(
            node.id(),
            0xFFFFU,
            @ui_protocol.Transition::Instant,
          )
          @ui_protocol.emit_set_visual(node.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            shadow: Some(
              @ui_protocol.BoxShadow::new(
                offset_x=0.0,
                offset_y=0.0,
                blur=0.0,
                spread=0.0,
                color=widget_color_alpha(wave_color, wave_alpha),
              ),
            ),
          })
          @ui_protocol.emit_set_transition(
            node.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=600.0,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          @ui_protocol.emit_set_visual(node.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            shadow: Some(
              @ui_protocol.BoxShadow::new(
                offset_x=0.0,
                offset_y=0.0,
                blur=0.0,
                spread=5.5,
                color=widget_color_alpha(wave_color, 0.0),
              ),
            ),
          })
          @ui_protocol.emit_set_transition(node.id(), 0xFFFFU, btn_transition)
        }
      Secondary | Ghost =>
        attach_click_ripple(node, color_fn=fn(t) {
          widget_color_alpha(t.accent_primary, 0.24)
        })
    }
    let handler_id = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => if !is_disabled_peek() { hovered.set(true) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          ..
        ) => {
          if is_disabled_peek() {
            return
          }
          trigger_feedback(local_x, local_y)
          on_click()
        }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            if is_disabled_peek() {
              return
            }
            trigger_feedback(44.0, 18.0)
            on_click()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      handler_id,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler_id) })
  }
  node
}

///|
/// Single-line controlled text input widget bound to a reactive `Signal[String]`.
/// Supports caret navigation, Shift/Ctrl selection, mouse drag selection, clipboard Copy/Cut/Paste,
/// Undo/Redo history, Naive UI hover/focus glow transitions, and IME composition.
pub fn text_input(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  secret~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(240.0),
  test_id? : String,
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let editor = TextEditState::new(initial=value.peek(), multiline=false)
  let font_size : Float = 14.0
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let focused = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let initial_theme = @ui_dsl.use_theme_peek()
  let init_val = value.peek()
  let input_cursor = if disabled {
    @ui_protocol.CursorIcon::NotAllowed
  } else {
    @ui_protocol.CursorIcon::Text
  }
  let input_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let mask_secret_visual = fn(raw : String) -> String {
    let sb = StringBuilder(capacity=raw.length() * 3)
    for _ in raw {
      sb.write_char('•')
    }
    sb.to_string()
  }
  let text_node = @ui_dsl.text_dyn(
    fn() {
      let cur = value.get()
      editor.sync_external(cur)
      if container_id.val is Some(cid) {
        @ui_protocol.emit_set_semantics(cid, {
          ..@ui_protocol.A11yProps::empty(),
          value: Some(
            if secret {
              if cur.length() > 0 {
                "[redacted]"
              } else {
                ""
              }
            } else {
              cur
            },
          ),
        })
      }
      if cur.length() == 0 {
        placeholder
      } else if secret {
        mask_secret_visual(cur)
      } else {
        cur
      }
    },
    size=font_size,
    color=if init_val.length() == 0 {
      initial_theme.text_muted
    } else {
      initial_theme.text_primary
    },
    overflow=@ui_protocol.TextOverflow::Clip,
    cursor=input_cursor,
    animate=@ui_dsl.theme_transition(),
  )
  let sync_selection = fn() {
    let (sel_lo, sel_hi) = editor.selection_range()
    @ui_protocol.emit_set_text_selection(
      text_node.id(),
      editor.caret(),
      sel_lo,
      sel_hi,
    )
  }
  sync_selection()
  let text_viewport = @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    height=@ui_protocol.Size::Px(20.0),
    align=@ui_protocol.Align::Center,
    children=[text_node],
  )
  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.clip_overflow(),
      @ui_dsl.cursor(input_cursor),
    ]),
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    width~,
    height=@ui_protocol.Size::Px(36.0),
    bg=initial_theme.bg_surface,
    radius=initial_theme.radius_sm,
    border_width=1.0,
    border_color=initial_theme.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=input_transition,
    test_id?,
    children=[text_viewport],
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let is_focused = !disabled && focused.get()
    let is_hovered = !disabled && hovered.get()
    let border_col = if disabled {
      t.border
    } else if is_focused {
      t.border_focus
    } else if is_hovered {
      t.accent_hover
    } else {
      t.border
    }
    let focus_shadow = if is_focused {
      @ui_protocol.BoxShadow::new(
        offset_x=0.0,
        offset_y=0.0,
        blur=4.0,
        spread=2.0,
        color=widget_color_alpha(t.border_focus, 0.25),
      )
    } else {
      @ui_protocol.BoxShadow::new(
        offset_x=0.0,
        offset_y=0.0,
        blur=0.0,
        spread=0.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
      )
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_sm),
      border_width: Some((1.0 : Float)),
      border_color: Some(border_col),
      shadow: Some(focus_shadow),
      opacity: if disabled {
        Some((0.5 : Float))
      } else {
        Some((1.0 : Float))
      },
      cursor: Some(input_cursor),
      clip_overflow: Some(true),
    }
  })
  @ui_dsl.bind_text_style(text_node, fn() {
    let t = @ui_dsl.use_theme()
    let is_empty = value.get().length() == 0
    {
      font_size,
      weight: @ui_protocol.FontWeight::Regular,
      color: if is_empty {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  container_id.val = Some(node.id())
  let mut input_state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    input_state = input_state | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    input_state = input_state | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  if secret {
    input_state = input_state | @ui_protocol.A11Y_STATE_SECRET
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::TextInput),
    label: Some(placeholder),
    value: Some(
      if secret {
        if init_val.length() > 0 {
          "[redacted]"
        } else {
          ""
        }
      } else {
        init_val
      },
    ),
    description: None,
    state_bits: Some(input_state),
  })
  if !disabled {
    let owner_id = text_node.id().value
    let dragging : Ref[Bool] = Ref(false)
    let dragged : Ref[Bool] = Ref(false)
    let clear_selection = fn() {
      dragging.val = false
      dragged.val = false
      editor.set_caret(editor.caret(), select=false)
      sync_selection()
    }
    let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
      if editor.text().length() == 0 {
        return 0
      }
      match
        @ui_protocol.hit_test_text(
          text_node.id(),
          local_x - (12.0 : Float),
          local_y - (8.0 : Float),
        ) {
        Some(idx) => idx
        None => editor.hit_test_approx(local_x, local_y, font_size, 12.0, 8.0)
      }
    }
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
        @ui_protocol.EventFrame::Focus(focused=is_f) => {
          focused.set(is_f)
          if !is_f {
            clear_selection()
            release_active_text_selection(owner_id)
          }
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if !read_only && editor.insert_text(content) {
            value.set(editor.text())
            sync_selection()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          match editor.handle_key(key_code, modifiers, read_only~) {
            TextKeyAction::TextChanged => {
              value.set(editor.text())
              sync_selection()
            }
            TextKeyAction::CursorMoved => {
              if editor.has_selection() {
                claim_active_text_selection(owner_id, clear_selection)
              }
              sync_selection()
            }
            TextKeyAction::Submit => on_submit(editor.text())
            TextKeyAction::Ignored => ()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) => {
          @ui_protocol.request_focus(node.id())
          claim_active_text_selection(owner_id, clear_selection)
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          let pos = hit_pos(local_x, local_y)
          editor.set_caret(pos, select=shift)
          dragging.val = true
          dragged.val = false
          sync_selection()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) =>
          if dragging.val {
            let pos = hit_pos(local_x, local_y)
            if pos != editor.caret() {
              dragged.val = true
            }
            editor.set_caret(pos, select=true)
            sync_selection()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => dragging.val = false
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) =>
          if dragged.val {
            dragged.val = false
          } else {
            @ui_protocol.request_focus(node.id())
            claim_active_text_selection(owner_id, clear_selection)
            let shift = (
                modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()
              ) !=
              0
            let pos = hit_pos(local_x, local_y)
            editor.set_caret(pos, select=shift)
            sync_selection()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerMove,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::TextInput,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::ImeCommit,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      input_handler,
    )
    @ui_reactive.on_cleanup(fn() {
      release_active_text_selection(owner_id)
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
}

///|
/// Multiline controlled text editor widget bound to a reactive `Signal[String]`.
/// Supports multiline editing (`Enter` newline, `Tab` indent, `Ctrl+Enter` submit),
/// Up/Down column-preserving navigation, mouse drag selection, clipboard Copy/Cut/Paste,
/// Undo/Redo history, Naive UI hover/focus glow transitions, scrollable viewport, and IME composition.
pub fn text_area(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(140.0),
  font_size~ : Float = 14.0,
  test_id? : String,
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let editor = TextEditState::new(initial=value.peek(), multiline=true)
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let focused = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let initial_theme = @ui_dsl.use_theme_peek()
  let init_val = value.peek()
  let area_cursor = if disabled {
    @ui_protocol.CursorIcon::NotAllowed
  } else {
    @ui_protocol.CursorIcon::Text
  }
  let area_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let text_node = @ui_dsl.text_dyn(
    fn() {
      let cur = value.get()
      editor.sync_external(cur)
      if container_id.val is Some(cid) {
        @ui_protocol.emit_set_semantics(cid, {
          ..@ui_protocol.A11yProps::empty(),
          value: Some(cur),
        })
      }
      if cur.length() == 0 {
        placeholder
      } else {
        cur
      }
    },
    size=font_size,
    color=if init_val.length() == 0 {
      initial_theme.text_muted
    } else {
      initial_theme.text_primary
    },
    cursor=area_cursor,
    animate=@ui_dsl.theme_transition(),
  )
  let sync_selection = fn() {
    let (sel_lo, sel_hi) = editor.selection_range()
    @ui_protocol.emit_set_text_selection(
      text_node.id(),
      editor.caret(),
      sel_lo,
      sel_hi,
    )
  }
  sync_selection()
  let inner = @ui_dsl.column(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    width=@ui_protocol.Size::Fill,
    children=[text_node],
  )
  let node = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([@ui_dsl.cursor(area_cursor)]),
    width~,
    height~,
    bg=initial_theme.bg_surface,
    radius=initial_theme.radius_sm,
    border_width=1.0,
    border_color=initial_theme.border,
    animate=area_transition,
    test_id?,
    children=[inner],
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let is_focused = !disabled && focused.get()
    let is_hovered = !disabled && hovered.get()
    let border_col = if disabled {
      t.border
    } else if is_focused {
      t.border_focus
    } else if is_hovered {
      t.accent_hover
    } else {
      t.border
    }
    let focus_shadow = if is_focused {
      @ui_protocol.BoxShadow::new(
        offset_x=0.0,
        offset_y=0.0,
        blur=4.0,
        spread=2.0,
        color=widget_color_alpha(t.border_focus, 0.25),
      )
    } else {
      @ui_protocol.BoxShadow::new(
        offset_x=0.0,
        offset_y=0.0,
        blur=0.0,
        spread=0.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
      )
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_sm),
      border_width: Some((1.0 : Float)),
      border_color: Some(border_col),
      shadow: Some(focus_shadow),
      opacity: if disabled {
        Some((0.5 : Float))
      } else {
        Some((1.0 : Float))
      },
      cursor: Some(area_cursor),
    }
  })
  @ui_dsl.bind_text_style(text_node, fn() {
    let t = @ui_dsl.use_theme()
    let is_empty = value.get().length() == 0
    {
      font_size,
      weight: @ui_protocol.FontWeight::Regular,
      color: if is_empty {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  container_id.val = Some(node.id())
  let mut area_state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    area_state = area_state | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    area_state = area_state | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::MultilineTextInput),
    label: Some(placeholder),
    value: Some(init_val),
    description: None,
    state_bits: Some(area_state),
  })
  if !disabled {
    let owner_id = text_node.id().value
    let dragging : Ref[Bool] = Ref(false)
    let dragged : Ref[Bool] = Ref(false)
    let clear_selection = fn() {
      dragging.val = false
      dragged.val = false
      editor.set_caret(editor.caret(), select=false)
      sync_selection()
    }
    let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
      if editor.text().length() == 0 {
        return 0
      }
      match
        @ui_protocol.hit_test_text(
          text_node.id(),
          local_x - (12.0 : Float),
          local_y - (8.0 : Float),
        ) {
        Some(idx) => idx
        None => editor.hit_test_approx(local_x, local_y, font_size, 12.0, 8.0)
      }
    }
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
        @ui_protocol.EventFrame::Focus(focused=is_f) => {
          focused.set(is_f)
          if !is_f {
            clear_selection()
            release_active_text_selection(owner_id)
          }
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if !read_only && editor.insert_text(content) {
            value.set(editor.text())
            sync_selection()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          match editor.handle_key(key_code, modifiers, read_only~) {
            TextKeyAction::TextChanged => {
              value.set(editor.text())
              sync_selection()
            }
            TextKeyAction::CursorMoved => {
              if editor.has_selection() {
                claim_active_text_selection(owner_id, clear_selection)
              }
              sync_selection()
            }
            TextKeyAction::Submit => on_submit(editor.text())
            TextKeyAction::Ignored => ()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) => {
          @ui_protocol.request_focus(node.id())
          claim_active_text_selection(owner_id, clear_selection)
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          let pos = hit_pos(local_x, local_y)
          editor.set_caret(pos, select=shift)
          dragging.val = true
          dragged.val = false
          sync_selection()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) =>
          if dragging.val {
            let pos = hit_pos(local_x, local_y)
            if pos != editor.caret() {
              dragged.val = true
            }
            editor.set_caret(pos, select=true)
            sync_selection()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => dragging.val = false
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) =>
          if dragged.val {
            dragged.val = false
          } else {
            @ui_protocol.request_focus(node.id())
            claim_active_text_selection(owner_id, clear_selection)
            let shift = (
                modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()
              ) !=
              0
            let pos = hit_pos(local_x, local_y)
            editor.set_caret(pos, select=shift)
            sync_selection()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerMove,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::TextInput,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::ImeCommit,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      input_handler,
    )
    @ui_reactive.on_cleanup(fn() {
      release_active_text_selection(owner_id)
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
}

///|
/// Scrollable container widget.
pub fn scroll_view(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  scrollbar_mode~ : @ui_protocol.ScrollbarMode = @ui_protocol.ScrollbarMode::Overlay,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  @ui_dsl.scroll_container(
    width~,
    height~,
    scrollbar_mode~,
    test_id?,
    children~,
  )
}

///|
/// Full-precision (`Double`) virtual list controller with Anchor-Row + Top-Delta stabilization.
/// Prevents `Float` mantissa jitter at 1,000,000+ rows and prevents viewport jump when dynamic rows
/// above the current anchor change height.
pub struct VirtualListState {
  default_height : Double
  scroll_y : @ui_reactive.Signal[Double]
  mut anchor_index : Int32
  mut anchor_top_delta : Double
  height_overrides : Map[Int32, Double]
  override_version : @ui_reactive.Signal[Int32]
}

///|
/// Construct a `VirtualListState` with default row height `default_height`.
pub fn VirtualListState::new(
  default_height~ : Double = 40.0,
) -> VirtualListState {
  let dh = if default_height < 1.0 { 1.0 } else { default_height }
  {
    default_height: dh,
    scroll_y: @ui_reactive.use_signal(0.0),
    anchor_index: 0,
    anchor_top_delta: 0.0,
    height_overrides: Map([]),
    override_version: @ui_reactive.use_signal(0),
  }
}

///|
/// Read the height of row `index` (`default_height` unless overridden).
pub fn VirtualListState::row_height(
  self : VirtualListState,
  index : Int32,
) -> Double {
  match self.height_overrides.get(index) {
    Some(h) => h
    None => self.default_height
  }
}

///|
/// Compute the exact `Double` pixel Y offset of row `index` from the top of the list.
pub fn VirtualListState::item_offset(
  self : VirtualListState,
  index : Int32,
) -> Double {
  if index <= 0 {
    return 0.0
  }
  let mut off = index.to_double() * self.default_height
  self.height_overrides.each(fn(k, h) {
    if k >= 0 && k < index {
      off = off + (h - self.default_height)
    }
  })
  if off < 0.0 {
    0.0
  } else {
    off
  }
}

///|
/// Compute total content height in `Double` pixels for `total` rows.
pub fn VirtualListState::total_height(
  self : VirtualListState,
  total : Int32,
) -> Double {
  if total <= 0 {
    return 0.0
  }
  self.item_offset(total)
}

///|
fn VirtualListState::recompute_anchor(
  self : VirtualListState,
  scroll_y : Double,
) -> Unit {
  let sy = if scroll_y < 0.0 { 0.0 } else { scroll_y }
  if self.height_overrides.length() == 0 {
    let idx = (sy / self.default_height).to_int()
    let clamped = if idx < 0 { 0 } else { idx }
    self.anchor_index = clamped
    self.anchor_top_delta = sy - clamped.to_double() * self.default_height
    return
  }
  // Start from estimated index and step to exact row containing `sy`.
  let mut idx = (sy / self.default_height).to_int()
  if idx < 0 {
    idx = 0
  }
  let mut off = self.item_offset(idx)
  while idx > 0 && off > sy {
    idx = idx - 1
    off = off - self.row_height(idx)
  }
  while off + self.row_height(idx) <= sy {
    off = off + self.row_height(idx)
    idx = idx + 1
  }
  self.anchor_index = idx
  self.anchor_top_delta = sy - off
}

///|
/// Current full-precision `Double` vertical scroll position.
pub fn VirtualListState::scroll_y(self : VirtualListState) -> Double {
  self.scroll_y.peek()
}

///|
/// Current viewport anchor `(anchor_row_index, top_delta_px)`.
pub fn VirtualListState::anchor(self : VirtualListState) -> (Int32, Double) {
  (self.anchor_index, self.anchor_top_delta)
}

///|
/// Set the vertical scroll offset in `Double` pixels and refresh the anchor row.
pub fn VirtualListState::set_scroll_y(
  self : VirtualListState,
  y : Double,
) -> Unit {
  let clamped = if y < 0.0 { 0.0 } else { y }
  self.recompute_anchor(clamped)
  self.scroll_y.set(clamped)
}

///|
/// Scroll relatively by `dy` pixels in `Double` precision.
pub fn VirtualListState::scroll_by(
  self : VirtualListState,
  dy : Double,
) -> Unit {
  self.set_scroll_y(self.scroll_y.peek() + dy)
}

///|
/// Jump directly so row `index` is aligned to the top of the viewport.
pub fn VirtualListState::scroll_to_index(
  self : VirtualListState,
  index : Int32,
) -> Unit {
  let idx = if index < 0 { 0 } else { index }
  self.set_scroll_y(self.item_offset(idx))
}

///|
/// Update a dynamic row's measured height; if `index < anchor_index`, shifts `scroll_y`
/// by the exact height delta so the visible anchor row experiences 0px visual jump!
pub fn VirtualListState::set_item_height(
  self : VirtualListState,
  index : Int32,
  new_height : Double,
) -> Unit {
  if index < 0 {
    return
  }
  let nh = if new_height < 1.0 { 1.0 } else { new_height }
  let old_h = self.row_height(index)
  if (nh - old_h).abs() < 1.0e-6 {
    return
  }
  if (nh - self.default_height).abs() < 1.0e-6 {
    self.height_overrides.remove(index)
  } else {
    self.height_overrides[index] = nh
  }
  let delta = nh - old_h
  if index < self.anchor_index {
    let next_sy = self.scroll_y.peek() + delta
    let clamped = if next_sy < 0.0 { 0.0 } else { next_sy }
    self.scroll_y.set(clamped)
    // Anchor row index and top delta remain invariant!
  }
  self.override_version.set(self.override_version.peek() + 1)
}

///|
/// Compute the visible `(start, end, top_spacer_px, bottom_spacer_px)` window in `Double` precision.
pub fn VirtualListState::visible_window(
  self : VirtualListState,
  total : Int32,
  viewport_height : Double,
  overscan~ : Int32 = 3,
) -> (Int32, Int32, Double, Double) {
  let _ = self.override_version.get()
  let sy = self.scroll_y.get()
  let n = if total < 0 { 0 } else { total }
  if n == 0 {
    return (0, 0, 0.0, 0.0)
  }
  let pad = if overscan < 0 { 0 } else { overscan }
  let vp = if viewport_height < 1.0 { 1.0 } else { viewport_height }
  let clamped_sy = if sy < 0.0 { 0.0 } else { sy }
  self.recompute_anchor(clamped_sy)
  let first_vis = if self.anchor_index > n { n } else { self.anchor_index }
  let start = if first_vis - pad < 0 { 0 } else { first_vis - pad }
  let mut y_cursor = self.item_offset(first_vis)
  let end_y = clamped_sy + vp
  let mut last_vis = first_vis
  while last_vis < n && y_cursor < end_y {
    y_cursor = y_cursor + self.row_height(last_vis)
    last_vis = last_vis + 1
  }
  let end = if last_vis + pad > n { n } else { last_vis + pad }
  let top_h = self.item_offset(start)
  let end_off = self.item_offset(end)
  let total_h = self.total_height(n)
  let bottom_h = if total_h > end_off { total_h - end_off } else { 0.0 }
  (start, end, top_h, bottom_h)
}

///|
/// High-performance virtualized list widget mounting only the visible viewport window
/// plus `overscan` buffer items. Uses `Double` scroll math for 1,000,000+ rows in O(viewport) nodes,
/// exposes semantic window metadata (`window=start..end total=N can_scroll_y=true`),
/// and supports `scroll_to_index` / `scroll_page` / `on_agent_query` offscreen reachability.
pub fn virtual_list(
  item_count : () -> Int32,
  item_height~ : Float,
  viewport_height~ : Float,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  overscan~ : Int32 = 3,
  scrollbar_mode~ : @ui_protocol.ScrollbarMode = @ui_protocol.ScrollbarMode::Overlay,
  label~ : String = "",
  test_id? : String,
  on_agent_query? : (String) -> Array[Int32],
  render_item : (Int32) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let row_h = if item_height < (1.0 : Float) {
    (1.0 : Float)
  } else {
    item_height
  }
  let vp_h = if viewport_height < (1.0 : Float) {
    (1.0 : Float)
  } else {
    viewport_height
  }
  let state = VirtualListState::new(default_height=row_h.to_double())
  virtual_list_dynamic(
    item_count,
    state~,
    viewport_height=vp_h,
    width~,
    overscan~,
    scrollbar_mode~,
    label~,
    test_id?,
    on_agent_query?,
    render_item,
  )
}

///|
/// Dynamic-height virtualized list backed by `VirtualListState` (`Double` offset + Anchor-Row stability)
/// with offscreen semantic window projection and Agent `scroll_to_index`/`scroll_page`/`on_agent_query`.
pub fn virtual_list_dynamic(
  item_count : () -> Int32,
  state~ : VirtualListState,
  viewport_height~ : Float,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  overscan~ : Int32 = 3,
  scrollbar_mode~ : @ui_protocol.ScrollbarMode = @ui_protocol.ScrollbarMode::Overlay,
  label~ : String = "",
  test_id? : String,
  on_agent_query? : (String) -> Array[Int32],
  render_item : (Int32) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let vp_h = if viewport_height < (1.0 : Float) {
    (1.0 : Float)
  } else {
    viewport_height
  }
  let window = @ui_reactive.use_memo(fn() {
    let raw_total = item_count()
    let (start, end, top_h, bottom_h) = state.visible_window(
      raw_total,
      vp_h.to_double(),
      overscan~,
    )
    (start, end, top_h, bottom_h)
  })

  let top_spacer = @ui_dsl.column(width=@ui_protocol.Size::Fill)
  let bottom_spacer = @ui_dsl.column(width=@ui_protocol.Size::Fill)

  let _ = @ui_reactive.use_effect(fn() {
    let (_, _, top_h, bottom_h) = window.get()
    @ui_protocol.emit_set_layout(top_spacer.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(Float::from_double(top_h))),
    })
    @ui_protocol.emit_set_layout(bottom_spacer.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(Float::from_double(bottom_h))),
    })
  })

  let visible_indices = @ui_reactive.use_memo(fn() {
    let (start, end, _, _) = window.get()
    let out : Array[Int32] = Array(capacity=end - start)
    for i in start..<end {
      out.push(i)
    }
    out
  })

  let list_body = @ui_dsl.for_each(
    fn() { visible_indices.get() },
    // kaguya-vet: allow(KGY002)
    key=fn(idx) { idx },
    fn(idx) {
      let rh = Float::from_double(state.row_height(idx))
      let row_node = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(rh),
        children=[render_item(idx)],
      )
      @ui_protocol.emit_set_semantics(row_node.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::ListItem),
      })
      row_node
    },
  )

  let scroller = @ui_dsl.scroll_container(
    width~,
    height=@ui_protocol.Size::Px(vp_h),
    scrollbar_mode~,
    test_id?,
    children=[top_spacer, list_body, bottom_spacer],
  )
  let _ = @ui_reactive.use_effect(fn() {
    let raw_total = item_count()
    let (start, end, _, _) = window.get()
    let total_h = state.total_height(raw_total)
    let can_scroll = total_h > vp_h.to_double() + 0.5
    let meta = "window=\{start}..\{end} total=\{raw_total} can_scroll_y=\{can_scroll}"
    let state_bits = if can_scroll {
      @ui_protocol.A11Y_STATE_CAN_SCROLL_Y
    } else {
      @ui_protocol.A11Y_STATE_NONE
    }
    @ui_protocol.emit_set_semantics(scroller.id(), {
      role: Some(@ui_protocol.A11yRole::List),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: None,
      description: Some(meta),
      state_bits: Some(state_bits),
    })
  })
  @ui_protocol.register_list_controller(scroller.id(), {
    scroll_to_index: fn(index) {
      let total = @ui_reactive.untracked(item_count)
      let clamped = if index < 0 {
        0
      } else if total > 0 && index >= total {
        total - 1
      } else {
        index
      }
      state.scroll_to_index(clamped)
      true
    },
    scroll_page: fn(down) {
      let step = vp_h.to_double() * 0.85
      let dy = if down { step } else { -step }
      state.scroll_by(dy)
      true
    },
    query: fn(q) {
      match on_agent_query {
        Some(f) => f(q)
        None => []
      }
    },
  })

  let scroll_handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Scroll(scroll_y~, ..) => {
        let total = @ui_reactive.untracked(item_count)
        let total_h = state.total_height(total)
        let max_scroll = if total_h > vp_h.to_double() {
          total_h - vp_h.to_double()
        } else {
          0.0
        }
        let target = scroll_y.to_double()
        let clamped = if target < 0.0 {
          0.0
        } else if target > max_scroll {
          max_scroll
        } else {
          target
        }
        state.set_scroll_y(clamped)
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    scroller.id(),
    @ui_protocol.EventKind::Scroll,
    scroll_handler,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(scroll_handler)
    @ui_protocol.unregister_list_controller(scroller.id())
  })
  scroller
}
