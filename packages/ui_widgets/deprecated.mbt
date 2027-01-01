///|
/// Deprecated compatibility shims retained for backwards-compatible upgrades.
/// Prefer the unified replacements noted on each function:
/// - `accordion` -> use `collapse`
/// - `text_area` -> use `textarea`
/// - `file_dropzone` / `upload_dropzone` -> use `upload`
/// - `hex_color_picker` -> use `color_picker` / `hex_color_picker`

///|
/// Deprecated: prefer `collapse` for multi-panel and single-panel disclosures.
/// Collapsible disclosure section (`accordion`) with 120Hz rotating chevron,
/// reactive `A11Y_STATE_EXPANDED`, and full `A11yAction::Expand` / `Collapse` automation support.
pub fn accordion(
  expanded : @ui_reactive.Signal[Bool],
  title~ : String = "Details",
  test_id? : String,
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let header_tid = match test_id {
    Some(tid) => Some("\{tid}-header")
    None => None
  }
  @ui_base.headless_disclosure(
    expanded~,
    label=title,
    render_trigger=fn(exp_sig, _hovered, _toggle) {
      let chevron_glyph = @ui_dsl.text_dyn(
        fn() { if exp_sig.get() { "▾" } else { "▸" } },
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t0.text_secondary,
        align=@ui_protocol.TextAlign::Center,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(chevron_glyph, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_secondary,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let chevron_box = @ui_dsl.row(
        width=@ui_protocol.Size::Px(16.0),
        height=@ui_protocol.Size::Px(16.0),
        flex_shrink=0.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        children=[chevron_glyph],
      )
      let header_text = @ui_dsl.text(
        title,
        size=14.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(header_text, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 14.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let title_wrap = @ui_dsl.column(
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        children=[header_text],
      )
      let header = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::symmetric(vertical=11.0, horizontal=14.0),
        gap=10.0,
        align=@ui_protocol.Align::Center,
        bg=t0.bg_surface,
        animate=@ui_dsl.theme_transition(),
        test_id?=header_tid,
        children=[chevron_box, title_wrap],
      )
      @ui_dsl.bind_visual_style(header, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface),
          cursor: Some(@ui_protocol.CursorIcon::Pointer),
        }
      })
      header
    },
    render_content=fn(exp_sig) {
      @ui_dsl.show(
        fn() { exp_sig.get() },
        exit_transition=@ui_protocol.Transition::Tween(
          duration_ms=160.0,
          easing=@ui_protocol.Easing::EaseInOut,
        ),
        exit_opacity=0.0,
        exit_ty=-4.0,
        fn() {
          let t_cur = @ui_dsl.use_theme_peek()
          let hairline = @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(1.0),
            bg=t_cur.border_subtle,
            animate=@ui_dsl.theme_transition(),
            children=[],
          )
          @ui_dsl.bind_visual_style(hairline, fn() {
            let t = @ui_dsl.use_theme()
            {
              ..@ui_protocol.VisualStyle::empty(),
              bg_color: Some(t.border_subtle),
            }
          })
          let body_content = @ui_dsl.column(
            gap=8.0,
            padding=@ui_protocol.Edge::symmetric(vertical=12.0, horizontal=14.0),
            width=@ui_protocol.Size::Fill,
            min_width=@ui_protocol.Size::Px(0.0),
            children=children(),
          )
          let body_box = @ui_dsl.column(
            style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
            width=@ui_protocol.Size::Fill,
            min_width=@ui_protocol.Size::Px(0.0),
            children=[hairline, body_content],
          )
          @ui_dsl.animate_enter(
            body_box,
            from_opacity=0.0,
            from_ty=-6.0,
            transition=@ui_protocol.Transition::spring_duration(
              duration_s=0.20,
              bounce=0.05,
            ),
          )
          body_box
        },
      )
    },
    render_container=fn(header, body) {
      let wrapper = @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
        width=@ui_protocol.Size::Fill,
        min_width=@ui_protocol.Size::Px(0.0),
        bg=t0.bg_surface,
        radius=t0.radius_md,
        border_width=1.0,
        border_color=t0.border_subtle,
        animate=@ui_dsl.theme_transition(),
        test_id?,
        children=[header, body],
      )
      @ui_dsl.bind_visual_style(wrapper, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface),
          radius: Some(t.radius_md),
          border_width: Some(1.0),
          border_color: Some(t.border_subtle),
          clip_overflow: Some(true),
        }
      })
      wrapper
    },
  )
}

///|
/// Deprecated: prefer `textarea` which supports `FormControlContext`, `status`,
/// `max_length` + `show_count`, `clearable`, `autosize`, and `size`.
/// Retained here for 100% backwards compatibility with existing callers.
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
    let focus_shadow = t.focus_ring_shadow(is_focused)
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
/// Deprecated: prefer `upload(..., trigger_mode=UploadTrigger::Dragger, accept_extensions=..., on_rejected=...)`.
/// Desktop drag-and-drop file upload zone styled after Naive UI `NUploadDragger`, wired
/// directly to `@ui_dsl.on_file_drop` with extension validation, animated file list,
/// and compact circular removal controls.
pub fn file_dropzone(
  files : @ui_reactive.Signal[Array[String]],
  accept_extensions~ : Array[String] = [],
  title~ : String = "Drop files here",
  hint~ : String = "Drag and drop files from your desktop",
  multiple~ : Bool = true,
  on_files? : (Array[String]) -> Unit,
  on_rejected? : (Array[String]) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let rejected_msg = @ui_reactive.use_signal("")
  let is_active = @ui_reactive.use_signal(false)
  let arrow_glyph = @ui_dsl.text(
    "↑",
    size=15.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=@ui_dsl.use_theme_peek().accent_primary,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(arrow_glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 15.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.accent_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let upload_badge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(32.0),
      @ui_dsl.h(32.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
    ]),
    children=[arrow_glyph],
  )
  let title_node = @ui_dsl.text(
    title,
    size=14.0,
    weight=@ui_protocol.FontWeight::SemiBold,
  )
  @ui_dsl.bind_text_style(title_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let hint_node = @ui_dsl.text(
    hint,
    size=12.0,
    color=@ui_dsl.use_theme_peek().text_secondary,
  )
  @ui_dsl.bind_text_style(hint_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_secondary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let zone = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(18.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active.get() {
          color_with_alpha(t.accent_primary, b'\x10')
        } else {
          t.bg_surface_secondary
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if !rejected_msg.get().is_empty() {
          ((1.5 : Float), t.danger)
        } else if is_active.get() {
          ((1.5 : Float), t.border_focus)
        } else {
          ((1.5 : Float), t.border)
        }
      }),
    ]),
    test_id?,
    children=[
      upload_badge,
      title_node,
      hint_node,
      @ui_dsl.show(fn() { !rejected_msg.get().is_empty() }, fn() {
        @ui_dsl.text_dyn(
          fn() { rejected_msg.get() },
          size=12.0,
          color=@ui_dsl.use_theme_peek().danger,
        )
      }),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.align(@ui_protocol.Align::Stretch),
        ]),
        children=[
          @ui_dsl.for_each(
            fn() { files.get() },
            key=fn(p) { p },
            fn(path) {
              let p = path
              let file_lbl = @ui_dsl.text(p, size=12.5)
              @ui_dsl.bind_text_style(file_lbl, fn() {
                let t = @ui_dsl.use_theme()
                {
                  font_size: 12.5,
                  weight: @ui_protocol.FontWeight::Regular,
                  color: t.text_primary,
                  align: @ui_protocol.TextAlign::Left,
                  monospace: false,
                }
              })
              let dismiss_glyph = @ui_dsl.text(
                "×",
                size=12.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=@ui_dsl.use_theme_peek().text_muted,
                align=@ui_protocol.TextAlign::Center,
              )
              @ui_dsl.bind_text_style(dismiss_glyph, fn() {
                let t = @ui_dsl.use_theme()
                {
                  font_size: 12.0,
                  weight: @ui_protocol.FontWeight::Medium,
                  color: t.text_muted,
                  align: @ui_protocol.TextAlign::Center,
                  monospace: false,
                }
              })
              let dismiss_btn = @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(20.0),
                  @ui_dsl.h(20.0),
                  @ui_dsl.radius(999.0),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.justify(@ui_protocol.Justify::Center),
                  @ui_dsl.animate(motion_color_transition()),
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                  @ui_dsl.border_dyn(fn() {
                    ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                  }),
                ]),
                children=[dismiss_glyph],
              )
              let _ = @ui_base.headless_button(dismiss_btn, "Remove \{p}", on_press=fn() {
                files.update(fn(arr) {
                  let kept : Array[String] = []
                  for item in arr {
                    if item != p {
                      kept.push(item)
                    }
                  }
                  kept
                })
              })
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.pad_xy(10.0, 6.0),
                  @ui_dsl.gap(8.0),
                  @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                  @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.animate(motion_color_transition()),
                  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                  @ui_dsl.border_dyn(fn() {
                    ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                  }),
                ]),
                children=[file_lbl, dismiss_btn],
              )
            },
            gap=4.0,
            stagger_ms=30.0,
            enter_ty=4.0,
            enter_transition=motion_fade_down(),
          ),
        ],
      ),
    ],
  )
  let focus_hid = @ui_protocol.register_handler(fn(evt) {
    if evt is @ui_protocol.EventFrame::Focus(focused~) {
      is_active.set(focused)
    }
  })
  @ui_protocol.emit_bind_event(
    zone.id(),
    @ui_protocol.EventKind::FocusChange,
    focus_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(focus_hid) })
  @ui_dsl.on_file_drop(zone, fn(paths, _x, _y) {
    let accepted : Array[String] = []
    let rejected : Array[String] = []
    for p in paths {
      if file_matches_extensions(p, accept_extensions) {
        accepted.push(p)
      } else {
        rejected.push(p)
      }
    }
    if !rejected.is_empty() {
      rejected_msg.set("Unsupported file type (\{rejected.length()})")
      if on_rejected is Some(cb) {
        cb(rejected)
      }
    } else {
      rejected_msg.set("")
    }
    if !accepted.is_empty() {
      let next_files = if multiple {
        let merged = files.peek().copy()
        for p in accepted {
          if !merged.contains(p) {
            merged.push(p)
          }
        }
        merged
      } else {
        [accepted[0]]
      }
      files.set(next_files)
      if on_files is Some(cb) {
        cb(next_files)
      }
    }
  })
  zone
}

///|
/// Deprecated: prefer `upload(..., trigger_mode=UploadTrigger::Dragger)`.
/// Naive UI-inspired Upload Dropzone with hoverable pick/drop surface, `accept_hint`,
/// `max_files` limit, `on_pick` callback (for `@platform_shell.open_file_dialog` or custom
/// uploaders), OS file-drop integration, and a reactive file list featuring human-readable
/// byte sizes, animated progress bars, status badges, and hoverable remove buttons.
pub fn upload_dropzone(
  files : @ui_reactive.Signal[Array[UploadFileItem]],
  title~ : String = "Click or drag files to upload",
  subtitle~ : String = "Single or batch upload supported",
  accept_hint~ : String = "",
  max_files? : Int32,
  disabled~ : Bool = false,
  test_id? : String,
  on_pick~ : () -> Unit = fn() {  },
  on_remove~ : (String) -> Unit = fn(_) {  },
  on_drop_paths~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "upload-dropzone"
  }
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let is_full_get = fn() -> Bool {
    match max_files {
      Some(lim) => lim >= 0 && files.get().length() >= lim
      None => false
    }
  }
  let is_full_peek = fn() -> Bool {
    match max_files {
      Some(lim) => lim >= 0 && files.peek().length() >= lim
      None => false
    }
  }

  let icon_node = fw_upload_dragger_icon()
  let title_node = @ui_dsl.text(
    title,
    size=16.0,
    weight=@ui_protocol.FontWeight::Regular,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(title_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 16.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })

  let drop_children : Array[@ui_dsl.Node] = [icon_node, title_node]
  if !subtitle.is_empty() {
    let sub_node = @ui_dsl.text(
      subtitle,
      size=13.0,
      color=@ui_dsl.use_theme_peek().text_muted,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(sub_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 13.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    drop_children.push(sub_node)
  }
  if !accept_hint.is_empty() || max_files is Some(_) {
    let meta_txt = @ui_dsl.text_dyn(
      fn() {
        let cur_n = files.get().length()
        match max_files {
          Some(lim) =>
            if accept_hint.is_empty() {
              "\{cur_n} / \{lim} files"
            } else {
              "\{accept_hint}  ·  \{cur_n} / \{lim}"
            }
          None => accept_hint
        }
      },
      size=12.0,
      color=@ui_dsl.use_theme_peek().text_muted,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(meta_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    drop_children.push(meta_txt)
  }
  for
    border_layer in fw_dashed_border_overlay(
      hovered,
      focused,
      disabled,
      is_full_get,
      "\{base_tid}-border-active",
    ) {
    drop_children.push(border_layer)
  }

  let drop_zone = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(16.0, 24.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id="\{base_tid}-area",
    children=drop_children,
  )
  @ui_dsl.bind_visual_style(drop_zone, fn() {
    let t = @ui_dsl.use_theme()
    let blocked = disabled || is_full_get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_secondary),
      radius: Some((4.0 : Float)),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if blocked {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })

  let _ = @ui_reactive.use_effect(fn() {
    let blocked = disabled || is_full_get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if blocked {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    @ui_protocol.emit_set_semantics(drop_zone.id(), {
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(title),
      value: Some("\{files.get().length()} files"),
      description: if subtitle.is_empty() {
        None
      } else {
        Some(subtitle)
      },
      state_bits: Some(bits),
    })
  })

  if !disabled {
    let zone_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Focus(focused=is_f) => focused.set(is_f)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if !is_full_peek() {
            on_pick()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ENTER ||
          key_code == @ui_protocol.KEY_SPACE => if !is_full_peek() { on_pick() }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::PointerEnter,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::PointerLeave,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::FocusChange,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::Click,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::KeyDown,
      zone_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(zone_hid) })
    @ui_dsl.on_file_drop(drop_zone, fn(paths, _x, _y) {
      if !is_full_peek() && !paths.is_empty() {
        on_drop_paths(paths)
      }
    })
  }

  let file_list = @ui_dsl.for_each_reactive(
    fn() { files.get() },
    key=fn(item) { item.id },
    fn(item_id, item_memo) {
      let rm_hovered = @ui_reactive.use_signal(false)
      let name_txt = @ui_dsl.text_dyn(
        fn() { item_memo.get().name },
        size=13.0,
        weight=@ui_protocol.FontWeight::Medium,
        overflow=@ui_protocol.TextOverflow::Ellipsis,
      )
      @ui_dsl.bind_text_style(name_txt, fn() {
        let t = @ui_dsl.use_theme()
        let st = item_memo.get().status
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: if st == UploadFileStatus::Error {
            t.danger
          } else {
            t.text_primary
          },
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let size_txt = @ui_dsl.text_dyn(
        fn() { fw_format_bytes(item_memo.get().size_bytes) },
        size=11.5,
        color=@ui_dsl.use_theme_peek().text_muted,
      )
      @ui_dsl.bind_text_style(size_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 11.5,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let status_txt = @ui_dsl.text_dyn(
        fn() {
          let it = item_memo.get()
          match it.status {
            Pending => "Pending"
            Uploading => {
              let pct = fw_clamp_i(
                (it.progress * (100.0 : Float) + (0.5 : Float)).to_int(),
                0,
                100,
              )
              "\{pct}%"
            }
            Done => "Done"
            Error => "Error"
          }
        },
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
      )
      @ui_dsl.bind_text_style(status_txt, fn() {
        let t = @ui_dsl.use_theme()
        let c = match item_memo.get().status {
          Pending => t.text_secondary
          Uploading => t.accent_primary
          Done => t.success
          Error => t.danger
        }
        {
          font_size: 11.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: c,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let status_pill = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(8.0, 2.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            match item_memo.get().status {
              Pending => t.bg_surface_secondary
              Uploading => widget_color_alpha(t.accent_primary, 0.14)
              Done => widget_color_alpha(t.success, 0.15)
              Error => widget_color_alpha(t.danger, 0.15)
            }
          }),
        ]),
        children=[status_txt],
      )

      let rm_glyph = @ui_dsl.text(
        "×",
        size=14.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(rm_glyph, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 14.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: if rm_hovered.get() {
            t.danger
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let rm_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(22.0),
          @ui_dsl.h(22.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            if rm_hovered.get() {
              widget_color_alpha(t.danger, 0.14)
            } else {
              @ui_protocol.Color::rgba(0, 0, 0, 0.0)
            }
          }),
        ]),
        test_id="\{base_tid}-remove-\{item_id}",
        children=[rm_glyph],
      )
      let rm_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => rm_hovered.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => rm_hovered.set(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        rm_btn.id(),
        @ui_protocol.EventKind::PointerEnter,
        rm_hid,
      )
      @ui_protocol.emit_bind_event(
        rm_btn.id(),
        @ui_protocol.EventKind::PointerLeave,
        rm_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(rm_hid) })
      let rm_wrapped = @ui_base.headless_button(
        rm_btn,
        "Remove file",
        disabled~,
        on_press=fn() {
          files.update(fn(arr) {
            let kept : Array[UploadFileItem] = []
            for it in arr {
              if it.id != item_id {
                kept.push(it)
              }
            }
            kept
          })
          on_remove(item_id)
        },
      )

      let top_row = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.row(
            flex_grow=1.0,
            min_width=@ui_protocol.Size::Px(0.0),
            gap=8.0,
            align=@ui_protocol.Align::Center,
            children=[name_txt, size_txt],
          ),
          @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
            status_pill, rm_wrapped,
          ]),
        ],
      )

      let progress_row = @ui_dsl.show(
        fn() { item_memo.get().status == UploadFileStatus::Uploading },
        fn() {
          let bar_w : Float = 220.0
          let fill = @ui_dsl.row(
            height=@ui_protocol.Size::Px(4.0),
            width=@ui_protocol.Size::Px(0.0),
            radius=999.0,
            bg=@ui_dsl.use_theme_peek().accent_primary,
            animate=@ui_protocol.Transition::snappy(),
          )
          @ui_dsl.bind_layout_style(fill, fn() {
            let frac = fw_clamp_f(item_memo.get().progress, 0.0, 1.0)
            {
              ..@ui_protocol.LayoutStyle::empty(),
              width: Some(@ui_protocol.Size::Px(bar_w * frac)),
            }
          })
          @ui_dsl.bind_visual_style(fill, fn() {
            let t = @ui_dsl.use_theme()
            {
              ..@ui_protocol.VisualStyle::empty(),
              bg_color: Some(t.accent_primary),
              radius: Some((999.0 : Float)),
            }
          })
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(bar_w),
              @ui_dsl.h(4.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.clip_overflow(),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            ]),
            children=[fill],
          )
        },
      )

      let err_row = @ui_dsl.show(
        fn() {
          let it = item_memo.get()
          it.status == UploadFileStatus::Error && !it.error_msg.is_empty()
        },
        fn() {
          @ui_dsl.text_dyn(
            fn() { item_memo.get().error_msg },
            size=11.5,
            color=@ui_dsl.use_theme_peek().danger,
          )
        },
      )

      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(12.0, 8.0),
          @ui_dsl.gap(5.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
          @ui_dsl.border_dyn(fn() {
            let t = @ui_dsl.use_theme()
            let bc = if item_memo.get().status == UploadFileStatus::Error {
              widget_color_alpha(t.danger, 0.5)
            } else {
              t.border_subtle
            }
            ((1.0 : Float), bc)
          }),
        ]),
        test_id="\{base_tid}-item-\{item_id}",
        children=[top_row, progress_row, err_row],
      )
    },
    gap=6.0,
  )

  @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, test_id?, children=[
    drop_zone, file_list,
  ])
}
