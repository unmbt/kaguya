///|
/// Selectable read-only text widgets supporting mouse drag selection,
/// `Ctrl+A`/`Cmd+A` select-all, `Ctrl+C`/`Cmd+C` clipboard copy (falling back to
/// full text when nothing is selected), `Escape` selection clearing, and reactive theming.

///|
let active_selection_clear : Ref[(UInt32, () -> Unit)?] = Ref(None)

///|
fn claim_active_text_selection(
  owner_id : UInt32,
  clear_fn : () -> Unit,
) -> Unit {
  match active_selection_clear.val {
    Some((prev_id, prev_clear)) =>
      if prev_id != owner_id {
        active_selection_clear.val = None
        prev_clear()
      }
    None => ()
  }
  active_selection_clear.val = Some((owner_id, clear_fn))
}

///|
fn release_active_text_selection(owner_id : UInt32) -> Unit {
  match active_selection_clear.val {
    Some((prev_id, _)) =>
      if prev_id == owner_id {
        active_selection_clear.val = None
      }
    None => ()
  }
}

///|
fn attach_selectable_text_behavior(
  node : @ui_dsl.Node,
  editor : TextEditState,
  size : Float,
) -> Unit {
  let owner_id = node.id().value
  let sync_selection = fn() {
    let (sel_lo, sel_hi) = editor.selection_range()
    @ui_protocol.emit_set_text_selection(
      node.id(),
      editor.caret(),
      sel_lo,
      sel_hi,
    )
  }
  let init_text = editor.text()
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::Text),
    label: Some(init_text),
    value: Some(init_text),
    description: None,
    state_bits: Some(
      @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_READ_ONLY,
    ),
  })
  sync_selection()
  let dragging : Ref[Bool] = Ref(false)
  let clear_selection = fn() {
    dragging.val = false
    editor.set_caret(editor.caret(), select=false)
    sync_selection()
  }
  let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
    match @ui_protocol.hit_test_text(node.id(), local_x, local_y) {
      Some(idx) => idx
      None => editor.hit_test_approx(local_x, local_y, size, 0.0, 0.0)
    }
  }
  let handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Focus(focused=is_f) =>
        if !is_f {
          clear_selection()
          release_active_text_selection(owner_id)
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
          editor.set_caret(pos, select=true)
          sync_selection()
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => dragging.val = false
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        ..
      ) => {
        let m = modifiers.to_int()
        let ctrl = (
            m &
            (
              @ui_protocol.KEY_MOD_CTRL.to_int() |
              @ui_protocol.KEY_MOD_META.to_int()
            )
          ) !=
          0
        let vk = if key_code >= 97U && key_code <= 122U {
          key_code - 32U
        } else {
          key_code
        }
        if ctrl && vk == @ui_protocol.KEY_A {
          claim_active_text_selection(owner_id, clear_selection)
          editor.select_all()
          sync_selection()
        } else if ctrl && vk == @ui_protocol.KEY_C {
          let sel = editor.selected_text()
          if sel.length() > 0 {
            @ui_protocol.clipboard_set_text(sel)
          } else {
            @ui_protocol.clipboard_set_text(editor.text())
          }
        } else if vk == @ui_protocol.KEY_ESCAPE {
          clear_selection()
          release_active_text_selection(owner_id)
        } else {
          match editor.handle_key(key_code, modifiers, read_only=true) {
            TextKeyAction::CursorMoved => {
              if editor.has_selection() {
                claim_active_text_selection(owner_id, clear_selection)
              }
              sync_selection()
            }
            _ => ()
          }
        }
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::FocusChange,
    handler,
  )
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::PointerDown,
    handler,
  )
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::PointerMove,
    handler,
  )
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::PointerUp,
    handler,
  )
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::KeyDown,
    handler,
  )
  @ui_reactive.on_cleanup(fn() {
    release_active_text_selection(owner_id)
    @ui_protocol.unregister_handler(handler)
  })
}

///|
/// Static selectable read-only text widget with drag highlight, `Ctrl/Cmd+A`,
/// `Ctrl/Cmd+C`, `Escape`, and reactive theme support.
pub fn selectable_text(
  content : String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let resolve_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match color_fn {
      Some(f) => f(t)
      None =>
        match color {
          Some(c) => c
          None => t.text_primary
        }
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=resolve_color(t0),
    align~,
    cursor=@ui_protocol.CursorIcon::Text,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  if (color_fn is Some(_) || color is None) &&
    @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_text_style(node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: size,
        weight,
        color: resolve_color(t),
        align,
        monospace: false,
      }
    })
  }
  let editor = TextEditState::new(initial=content, multiline=true)
  attach_selectable_text_behavior(node, editor, size)
  node
}

///|
/// Reactive selectable read-only text widget whose content updates dynamically
/// while preserving drag highlight, `Ctrl/Cmd+A`, `Ctrl/Cmd+C`, `Escape`, and theme binding.
pub fn selectable_text_dyn(
  content : () -> String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let resolve_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match color_fn {
      Some(f) => f(t)
      None =>
        match color {
          Some(c) => c
          None => t.text_primary
        }
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let editor = TextEditState::new(initial="", multiline=true)
  let node_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)
  let node = @ui_dsl.text_dyn(
    fn() {
      let cur = content()
      editor.sync_external(cur)
      if node_id_ref.val is Some(nid) {
        @ui_protocol.emit_set_semantics(nid, {
          ..@ui_protocol.A11yProps::empty(),
          label: Some(cur),
          value: Some(cur),
        })
        let (sel_lo, sel_hi) = editor.selection_range()
        @ui_protocol.emit_set_text_selection(
          nid,
          editor.caret(),
          sel_lo,
          sel_hi,
        )
      }
      cur
    },
    size~,
    weight~,
    color=resolve_color(t0),
    align~,
    cursor=@ui_protocol.CursorIcon::Text,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  node_id_ref.val = Some(node.id())
  if (color_fn is Some(_) || color is None) &&
    @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_text_style(node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: size,
        weight,
        color: resolve_color(t),
        align,
        monospace: false,
      }
    })
  }
  attach_selectable_text_behavior(node, editor, size)
  node
}
