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
/// Standard clickable button widget emitting a styled container and click handler.
pub fn button(
  label : String,
  variant~ : ButtonVariant = Primary,
  disabled~ : Bool = false,
  test_id~ : String? = None,
  on_click~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let bg = match variant {
    Primary => Some(@ui_dsl.theme_accent_primary())
    Secondary => Some(@ui_dsl.theme_surface_secondary())
    Ghost => None
    Danger => Some(@ui_dsl.theme_danger())
  }
  let fg = match variant {
    Primary | Danger => @ui_protocol.Color::hex(0xFFFFFFU)
    Secondary | Ghost => @ui_dsl.theme_text_primary()
  }
  let node = @ui_dsl.row(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=16.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg~,
    radius=8.0,
    test_id~,
    children=[
      @ui_dsl.text(
        label,
        size=14.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=fg,
      ),
    ],
  )
  if !disabled {
    let handler_id = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          on_click()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler_id,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler_id) })
  }
  node
}

///|
/// Single-line controlled text input widget bound to a reactive `Signal[String]`.
pub fn text_input(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  disabled~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(240.0),
  test_id~ : String? = None,
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let node = @ui_dsl.row(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    width~,
    bg=Some(@ui_protocol.Color::hex(0xFFFFFFU)),
    radius=6.0,
    border_width=Some(1.0),
    border_color=Some(@ui_dsl.theme_border()),
    test_id~,
    children=[
      @ui_dsl.text_dyn(
        fn() {
          let cur = value.get()
          if cur.length() == 0 {
            placeholder
          } else {
            cur
          }
        },
        size=14.0,
        color=@ui_dsl.theme_text_primary(),
      ),
    ],
  )
  if !disabled {
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Text(content~, ..) =>
          value.set(value.peek() + content)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == 13U {
            on_submit(value.peek())
          } else if key_code == 8U {
            let cur = value.peek()
            if cur.length() > 0 {
              let view = cur[:cur.length() - 1]
              value.set(view.to_owned())
            }
          }
        _ => ()
      }
    })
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
  test_id~ : String? = None,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  @ui_dsl.scroll_container(width~, height~, test_id~, children~)
}
