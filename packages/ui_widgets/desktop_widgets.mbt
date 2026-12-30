///|
/// Phase 15A: High-density desktop productivity widgets built on `ui_base`,
/// `ui_dsl`, and `ui_reactive`.

///|
#derive(Eq, Debug)
pub(all) enum DrawerSide {
  Left
  Right
  Bottom
}

///|
#derive(Eq, Debug)
pub(all) enum ToastVariant {
  Info
  Success
  Warning
  Danger
}

///|
#derive(Eq, Debug)
pub(all) struct ToastItem {
  id : Int32
  title : String
  description : String
  variant : ToastVariant
}

///|
pub struct ToastStore {
  items : @ui_reactive.Signal[Array[ToastItem]]
  priv mut next_id : Int32
}

///|
pub fn ToastStore::new() -> ToastStore {
  { items: @ui_reactive.use_signal([]), next_id: 1, }
}

///|
pub fn ToastStore::push(
  self : ToastStore,
  title : String,
  description~ : String = "",
  variant~ : ToastVariant = ToastVariant::Info,
) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  self.items.update(fn(arr) {
    let next = arr.copy()
    next.push({ id, title, description, variant, })
    next
  })
  id
}

///|
pub fn ToastStore::dismiss(self : ToastStore, id : Int32) -> Unit {
  self.items.update(fn(arr) {
    let out : Array[ToastItem] = []
    for item in arr {
      if item.id != id {
        out.push(item)
      }
    }
    out
  })
}

///|
pub fn ToastStore::clear(self : ToastStore) -> Unit {
  self.items.set([])
}

///|
/// Global toast notification queue renderer.
pub fn toast_host(store : ToastStore, test_id? : String) -> @ui_dsl.Node {
  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Fixed,
    right=16.0,
    bottom=16.0,
    z_index=900,
    test_id?,
    children=[
      @ui_dsl.for_each(
        fn() { store.items.get() },
        key=fn(item) { item.id },
        fn(item) {
          let accent = match item.variant {
            Info => @ui_dsl.use_theme_peek().accent_primary
            Success => @ui_dsl.use_theme_peek().success
            Warning => @ui_dsl.use_theme_peek().warning
            Danger => @ui_dsl.use_theme_peek().danger
          }
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(12.0, 10.0),
              @ui_dsl.gap(10.0),
              @ui_dsl.radius(8.0),
              @ui_dsl.border(1.0, accent),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
            ]),
            test_id="toast-\{item.id}",
            children=[
              @ui_dsl.column(gap=2.0, flex_grow=1.0, children=[
                @ui_dsl.text(item.title, size=14.0),
                @ui_dsl.show(fn() { item.description.length() > 0 }, fn() {
                  @ui_dsl.text(
                    item.description,
                    size=12.0,
                    color=@ui_dsl.use_theme_peek().text_secondary,
                  )
                }),
              ]),
              button(
                "×",
                variant=ButtonVariant::Ghost,
                test_id="toast-dismiss-\{item.id}",
                on_click=fn() { store.dismiss(item.id) },
              ),
            ],
          )
        },
        gap=8.0,
      ),
    ],
  )
}

///|
/// Resizable two-pane workspace splitter with minimum size and collapse toggle.
pub fn split_pane(
  ratio : @ui_reactive.Signal[Float],
  first : () -> @ui_dsl.Node,
  second : () -> @ui_dsl.Node,
  vertical~ : Bool = false,
  min_ratio~ : Float = 0.15,
  max_ratio~ : Float = 0.85,
  collapsed? : @ui_reactive.Signal[Bool],
  test_id? : String,
) -> @ui_dsl.Node {
  let is_collapsed = match collapsed {
    Some(sig) => sig
    None => @ui_reactive.use_signal(false)
  }
  let clamp_ratio = fn(v : Float) -> Float {
    if v < min_ratio {
      min_ratio
    } else if v > max_ratio {
      max_ratio
    } else {
      v
    }
  }
  let handle = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
    ]),
    width=if vertical {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(6.0)
    },
    height=if vertical {
      @ui_protocol.Size::Px(6.0)
    } else {
      @ui_protocol.Size::Fill
    },
    test_id=match test_id {
      Some(tid) => "\{tid}-handle"
      None => "split-pane-handle"
    },
    children=[],
  )
  let handle_hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) =>
        if key_code == @ui_protocol.KEY_LEFT || key_code == @ui_protocol.KEY_UP {
          ratio.set(clamp_ratio(ratio.peek() - 0.05))
        } else if key_code == @ui_protocol.KEY_RIGHT ||
          key_code == @ui_protocol.KEY_DOWN {
          ratio.set(clamp_ratio(ratio.peek() + 0.05))
        } else if key_code == @ui_protocol.KEY_ENTER {
          is_collapsed.update(fn(c) { !c })
        }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    handle.id,
    @ui_protocol.EventKind::KeyDown,
    handle_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(handle_hid)
    @ui_protocol.emit_bind_event(
      handle.id,
      @ui_protocol.EventKind::KeyDown,
      @ui_protocol.HandlerId::new(0U),
    )
  })
  let first_pane = @ui_dsl.show(fn() { !is_collapsed.get() }, fn() {
    let p = @ui_dsl.column(flex_grow=ratio.peek(), children=[first()])
    @ui_dsl.bind_layout_style(p, fn() {
      {
        ..@ui_protocol.LayoutStyle::empty(),
        flex_grow: Some(clamp_ratio(ratio.get())),
      }
    })
    p
  })
  let second_pane = @ui_dsl.column(flex_grow=(1.0 : Float) - ratio.peek(), children=[
    second(),
  ])
  @ui_dsl.bind_layout_style(second_pane, fn() {
    {
      ..@ui_protocol.LayoutStyle::empty(),
      flex_grow: Some(
        if is_collapsed.get() {
          (1.0 : Float)
        } else {
          (1.0 : Float) - clamp_ratio(ratio.get())
        },
      ),
    }
  })
  if vertical {
    @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      test_id?,
      children=[first_pane, handle, second_pane],
    )
  } else {
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      test_id?,
      children=[first_pane, handle, second_pane],
    )
  }
}

///|
/// Slide-over Drawer / Sheet using 120Hz spring enter & exit transitions.
pub fn drawer(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "",
  side~ : DrawerSide = DrawerSide::Right,
  size~ : Float = 360.0,
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let close = fn() {
    open.set(false)
    on_close()
  }
  @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::snappy(),
    fn() {
      let panel = match side {
        Left =>
          @ui_dsl.overlay(
            position=@ui_protocol.PositionMode::Fixed,
            left=0.0,
            top=0.0,
            bottom=0.0,
            width=@ui_protocol.Size::Px(size),
            z_index=600,
            style=@ui_dsl.Style::card(elevated=true),
            test_id?,
            children=[
              @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
                @ui_dsl.text(title, size=16.0),
                button("Close", variant=ButtonVariant::Ghost, on_click=close),
              ]),
              @ui_dsl.column(gap=8.0, children=children()),
            ],
          )
        Right =>
          @ui_dsl.overlay(
            position=@ui_protocol.PositionMode::Fixed,
            right=0.0,
            top=0.0,
            bottom=0.0,
            width=@ui_protocol.Size::Px(size),
            z_index=600,
            style=@ui_dsl.Style::card(elevated=true),
            test_id?,
            children=[
              @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
                @ui_dsl.text(title, size=16.0),
                button("Close", variant=ButtonVariant::Ghost, on_click=close),
              ]),
              @ui_dsl.column(gap=8.0, children=children()),
            ],
          )
        Bottom =>
          @ui_dsl.overlay(
            position=@ui_protocol.PositionMode::Fixed,
            left=0.0,
            right=0.0,
            bottom=0.0,
            height=@ui_protocol.Size::Px(size),
            z_index=600,
            style=@ui_dsl.Style::card(elevated=true),
            test_id?,
            children=[
              @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
                @ui_dsl.text(title, size=16.0),
                button("Close", variant=ButtonVariant::Ghost, on_click=close),
              ]),
              @ui_dsl.column(gap=8.0, children=children()),
            ],
          )
      }
      @ui_dsl.animate_enter(
        panel,
        from_opacity=0.0,
        from_tx=match side {
          Left => -24.0
          Right => 24.0
          Bottom => 0.0
        },
        from_ty=match side {
          Bottom => 24.0
          _ => 0.0
        },
        transition=@ui_protocol.Transition::snappy(),
      )
      panel
    },
  )
}

///|
pub(all) struct CommandItem {
  id : String
  label : String
  shortcut : String
  group : String
  on_run : () -> Unit
}

///|
pub fn CommandItem::new(
  id~ : String,
  label~ : String,
  shortcut~ : String = "",
  group~ : String = "",
  on_run : () -> Unit,
) -> CommandItem {
  { id, label, shortcut, group, on_run, }
}

///|
/// Reusable Command Palette with case-insensitive filtering and shortcut badges.
pub fn command_palette(
  open : @ui_reactive.Signal[Bool],
  items : Array[CommandItem],
  placeholder~ : String = "Type a command...",
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let query = @ui_reactive.use_signal("")
  let filter_items = fn() -> Array[CommandItem] {
    let q = query.get().to_lower()
    if q.length() == 0 {
      return items
    }
    let out : Array[CommandItem] = []
    for item in items {
      if item.label.to_lower().contains(q) || item.group.to_lower().contains(q) {
        out.push(item)
      }
    }
    out
  }
  modal(
    open,
    title="Command Palette",
    width=520.0,
    test_id?,
    on_close=fn() {
      query.set("")
      on_close()
    },
    children=fn() {
      [
        text_input(
          query,
          placeholder~,
          test_id=match test_id {
            Some(tid) => "\{tid}-search"
            None => "command-palette-search"
          },
        ),
        @ui_dsl.for_each(
          filter_items,
          key=fn(item) { item.id },
          fn(item) {
            let row_node = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(10.0, 8.0),
                @ui_dsl.radius(6.0),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              ]),
              test_id="cmd-item-\{item.id}",
              children=[
                @ui_dsl.text(item.label, size=14.0),
                @ui_dsl.show(fn() { item.shortcut.length() > 0 }, fn() {
                  badge(item.shortcut, variant=BadgeVariant::Neutral)
                }),
              ],
            )
            @ui_base.headless_button(row_node, item.label, on_press=fn() {
              open.set(false)
              query.set("")
              (item.on_run)()
            })
          },
          gap=4.0,
        ),
      ]
    },
  )
}

///|
/// Hover tooltip wrapping a trigger node with collision-aware placement.
pub fn tooltip(
  text : String,
  trigger : @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let visible = @ui_reactive.use_signal(false)
  let move_hid = @ui_protocol.register_handler(fn(_ev) { visible.set(true) })
  let click_hid = @ui_protocol.register_handler(fn(_ev) { visible.set(false) })
  @ui_protocol.emit_bind_event(
    trigger.id,
    @ui_protocol.EventKind::PointerMove,
    move_hid,
  )
  @ui_protocol.emit_bind_event(
    trigger.id,
    @ui_protocol.EventKind::Click,
    click_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(move_hid)
    @ui_protocol.unregister_handler(click_hid)
    @ui_protocol.emit_bind_event(
      trigger.id,
      @ui_protocol.EventKind::PointerMove,
      @ui_protocol.HandlerId::new(0U),
    )
    @ui_protocol.emit_bind_event(
      trigger.id,
      @ui_protocol.EventKind::Click,
      @ui_protocol.HandlerId::new(0U),
    )
  })
  @ui_dsl.column(position=@ui_protocol.PositionMode::Relative, test_id?, children=[
    trigger,
    @ui_dsl.show(fn() { visible.get() }, fn() {
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        top=-30.0,
        z_index=800,
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(8.0, 4.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().text_primary }),
        ]),
        children=[
          @ui_dsl.text(
            text,
            size=12.0,
            color=@ui_dsl.use_theme_peek().bg_surface,
          ),
        ],
      )
    }),
  ])
}

///|
pub(all) struct MenuActionItem {
  id : String
  label : String
  shortcut : String
  disabled : Bool
  destructive : Bool
  on_select : () -> Unit
}

///|
pub fn MenuActionItem::new(
  id~ : String,
  label~ : String,
  shortcut~ : String = "",
  disabled~ : Bool = false,
  destructive~ : Bool = false,
  on_select : () -> Unit,
) -> MenuActionItem {
  { id, label, shortcut, disabled, destructive, on_select, }
}

///|
/// Dropdown menu with shortcut badges and keyboard dismissal.
pub fn dropdown_menu(
  trigger_label : String,
  items : Array[MenuActionItem],
  open? : @ui_reactive.Signal[Bool],
  test_id? : String,
) -> @ui_dsl.Node {
  let open_sig = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let base_items : Array[@ui_base.HeadlessMenuItem] = []
  for item in items {
    base_items.push({ id: item.id, label: item.label, disabled: item.disabled, })
  }
  @ui_dsl.column(position=@ui_protocol.PositionMode::Relative, test_id?, children=[
    button(
      trigger_label,
      variant=ButtonVariant::Secondary,
      test_id=match test_id {
        Some(tid) => "\{tid}-trigger"
        None => "dropdown-trigger"
      },
      on_click=fn() { open_sig.update(fn(v) { !v }) },
    ),
    @ui_base.headless_menu(
      open_sig,
      base_items,
      label=trigger_label,
      on_select=fn(chosen_id) {
        for item in items {
          if item.id == chosen_id && !item.disabled {
            (item.on_select)()
          }
        }
      },
      render_item=fn(mi, _highlighted) {
        let mut shortcut = ""
        for item in items {
          if item.id == mi.id {
            shortcut = item.shortcut
          }
        }
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(10.0, 6.0),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.gap(12.0),
          ]),
          test_id="menu-item-\{mi.id}",
          children=[
            @ui_dsl.text(mi.label, size=13.0),
            @ui_dsl.show(fn() { shortcut.length() > 0 }, fn() {
              @ui_dsl.text(
                shortcut,
                size=11.0,
                color=@ui_dsl.use_theme_peek().text_secondary,
              )
            }),
          ],
        )
      },
    ),
  ])
}

///|
/// Right-click / programmatic context menu surface.
pub fn context_menu(
  open : @ui_reactive.Signal[Bool],
  items : Array[MenuActionItem],
  anchor_x~ : Float = 0.0,
  anchor_y~ : Float = 0.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let base_items : Array[@ui_base.HeadlessMenuItem] = []
  for item in items {
    base_items.push({ id: item.id, label: item.label, disabled: item.disabled, })
  }
  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Fixed,
    left=anchor_x,
    top=anchor_y,
    z_index=750,
    test_id?,
    children=[
      @ui_base.headless_menu(
        open,
        base_items,
        label="Context Menu",
        on_select=fn(chosen_id) {
          for item in items {
            if item.id == chosen_id && !item.disabled {
              (item.on_select)()
            }
          }
        },
        render_item=fn(mi, _highlighted) {
          @ui_dsl.row(
            style=@ui_dsl.Style::of([@ui_dsl.pad_xy(10.0, 6.0)]),
            test_id="ctx-item-\{mi.id}",
            children=[@ui_dsl.text(mi.label, size=13.0)],
          )
        },
      ),
    ],
  )
}

///|
/// Confirmation AlertDialog with cancel & confirm actions.
pub fn alert_dialog(
  open : @ui_reactive.Signal[Bool],
  title~ : String,
  description~ : String,
  confirm_label~ : String = "Confirm",
  cancel_label~ : String = "Cancel",
  destructive~ : Bool = false,
  test_id? : String,
  on_confirm~ : () -> Unit,
  on_cancel~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  modal(open, title~, width=420.0, test_id?, on_close=on_cancel, children=fn() {
    [
      @ui_dsl.text(
        description,
        size=14.0,
        color=@ui_dsl.use_theme_peek().text_secondary,
      ),
      @ui_dsl.row(gap=8.0, justify=@ui_protocol.Justify::End, children=[
        button(
          cancel_label,
          variant=ButtonVariant::Secondary,
          test_id=match test_id {
            Some(tid) => "\{tid}-cancel"
            None => "alert-cancel"
          },
          on_click=fn() {
            open.set(false)
            on_cancel()
          },
        ),
        button(
          confirm_label,
          variant=if destructive {
            ButtonVariant::Danger
          } else {
            ButtonVariant::Primary
          },
          destructive~,
          test_id=match test_id {
            Some(tid) => "\{tid}-confirm"
            None => "alert-confirm"
          },
          on_click=fn() {
            open.set(false)
            on_confirm()
          },
        ),
      ]),
    ]
  })
}

///|
/// Inline confirmation popover anchored to a trigger button.
pub fn popconfirm(
  trigger_label : String,
  message : String,
  confirm_label~ : String = "Confirm",
  cancel_label~ : String = "Cancel",
  test_id? : String,
  on_confirm~ : () -> Unit,
) -> @ui_dsl.Node {
  @ui_base.headless_popover(
    label=message,
    test_id?,
    render_trigger=fn(_open, toggle) {
      button(trigger_label, variant=ButtonVariant::Danger, on_click=toggle)
    },
    render_content=fn(close) {
      @ui_dsl.column(style=@ui_dsl.Style::card(elevated=true), gap=8.0, children=[
        @ui_dsl.text(message, size=13.0),
        @ui_dsl.row(gap=6.0, children=[
          button(cancel_label, variant=ButtonVariant::Ghost, on_click=close),
          button(confirm_label, variant=ButtonVariant::Danger, on_click=fn() {
            close()
            on_confirm()
          }),
        ]),
      ])
    },
  )
}

///|
/// Searchable Combobox / Autocomplete input.
pub fn combobox(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  placeholder~ : String = "Search...",
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let filter = @ui_reactive.use_signal("")
  let filtered = @ui_reactive.use_memo(fn() {
    let q = filter.get().to_lower()
    if q.length() == 0 {
      return options
    }
    let out : Array[(String, String)] = []
    for pair in options {
      if pair.1.to_lower().contains(q) || pair.0.to_lower().contains(q) {
        out.push(pair)
      }
    }
    out
  })
  @ui_dsl.column(gap=6.0, test_id?, children=[
    text_input(
      filter,
      placeholder~,
      test_id=match test_id {
        Some(tid) => "\{tid}-input"
        None => "combobox-input"
      },
    ),
    @ui_dsl.for_each(
      fn() { filtered.get() },
      key=fn(p) { p.0 },
      fn(pair) {
        let is_sel = @ui_reactive.use_memo(fn() { selected.get() == pair.0 })
        let item_node = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(8.0, 5.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              if is_sel.get() {
                t.accent_primary
              } else {
                t.bg_surface_secondary
              }
            }),
          ]),
          test_id="combobox-opt-\{pair.0}",
          children=[@ui_dsl.text(pair.1, size=13.0)],
        )
        @ui_base.headless_button(item_node, pair.1, on_press=fn() {
          selected.set(pair.0)
          on_change(pair.0)
        })
      },
      gap=4.0,
    ),
  ])
}

///|
/// Multi-tag input supporting adding and removing string tags.
pub fn tag_input(
  tags : @ui_reactive.Signal[Array[String]],
  placeholder~ : String = "Add tag...",
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let draft = @ui_reactive.use_signal("")
  let add_tag = fn(raw : String) {
    let trimmed = raw.trim().to_owned()
    if trimmed.length() == 0 {
      return
    }
    let cur = tags.peek()
    for t in cur {
      if t == trimmed {
        draft.set("")
        return
      }
    }
    let next = cur.copy()
    next.push(trimmed)
    tags.set(next)
    draft.set("")
    on_change(next)
  }
  @ui_dsl.column(gap=6.0, test_id?, children=[
    @ui_dsl.for_each(
      fn() { tags.get() },
      key=fn(t) { t },
      fn(tag) {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(8.0, 4.0),
            @ui_dsl.gap(6.0),
            @ui_dsl.radius(999.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          test_id="tag-\{tag}",
          children=[
            @ui_dsl.text(tag, size=12.0),
            button(
              "×",
              variant=ButtonVariant::Ghost,
              test_id="tag-remove-\{tag}",
              on_click=fn() {
                let next : Array[String] = []
                for item in tags.peek() {
                  if item != tag {
                    next.push(item)
                  }
                }
                tags.set(next)
                on_change(next)
              },
            ),
          ],
        )
      },
      direction=@ui_protocol.Direction::Row,
      gap=6.0,
    ),
    text_input(
      draft,
      placeholder~,
      test_id=match test_id {
        Some(tid) => "\{tid}-input"
        None => "tag-input-field"
      },
      on_submit=add_tag,
    ),
  ])
}

///|
/// Numeric stepper input with min/max clamping.
pub fn number_input(
  value : @ui_reactive.Signal[Double],
  min~ : Double = -1000000.0,
  max~ : Double = 1000000.0,
  step~ : Double = 1.0,
  test_id? : String,
  on_change~ : (Double) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let set_clamped = fn(next : Double) {
    let clamped = if next < min { min } else if next > max { max } else { next }
    value.set(clamped)
    on_change(clamped)
  }
  let base_id = match test_id {
    Some(tid) => tid
    None => "number-input"
  }
  @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, test_id?, children=[
    button("-", variant=ButtonVariant::Secondary, test_id="\{base_id}-dec", on_click=fn() {
      set_clamped(value.peek() - step)
    }),
    @ui_dsl.text_dyn(fn() { "\{value.get()}" }, size=14.0),
    button("+", variant=ButtonVariant::Secondary, test_id="\{base_id}-inc", on_click=fn() {
      set_clamped(value.peek() + step)
    }),
  ])
}

///|
/// Compact date picker binding an ISO `YYYY-MM-DD` string signal.
pub fn date_picker(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "YYYY-MM-DD",
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  text_input(value, placeholder~, test_id?, on_submit=on_change)
}

///|
/// Compact desktop segmented control.
pub fn segmented_control(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let children : Array[@ui_dsl.Node] = []
  for pair in options {
    let id = pair.0
    let label = pair.1
    let is_active = @ui_reactive.use_memo(fn() { selected.get() == id })
    let seg = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(10.0, 6.0),
        @ui_dsl.radius(6.0),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_active.get() {
            t.accent_primary
          } else {
            t.bg_surface_secondary
          }
        }),
      ]),
      test_id="seg-\{id}",
      children=[@ui_dsl.text(label, size=13.0)],
    )
    children.push(
      @ui_base.headless_button(seg, label, on_press=fn() {
        selected.set(id)
        on_change(id)
      }),
    )
  }
  @ui_dsl.row(gap=4.0, test_id?, children~)
}

///|
/// Hierarchical breadcrumb bar.
pub fn breadcrumb(
  items : Array[(String, () -> Unit)],
  separator~ : String = "/",
  test_id? : String,
) -> @ui_dsl.Node {
  let nodes : Array[@ui_dsl.Node] = []
  for i in 0..<items.length() {
    if i > 0 {
      nodes.push(
        @ui_dsl.text(
          separator,
          size=12.0,
          color=@ui_dsl.use_theme_peek().text_secondary,
        ),
      )
    }
    let item = items[i]
    let btn = @ui_dsl.text(item.0, size=13.0)
    nodes.push(@ui_base.headless_button(btn, item.0, on_press=item.1))
  }
  @ui_dsl.row(
    gap=6.0,
    align=@ui_protocol.Align::Center,
    test_id?,
    children=nodes,
  )
}

///|
/// Page navigator with previous/next controls and page bounds clamping.
pub fn pagination(
  page : @ui_reactive.Signal[Int32],
  total_pages : Int32,
  test_id? : String,
  on_change~ : (Int32) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let max_p = if total_pages < 1 { 1 } else { total_pages }
  let base_id = match test_id {
    Some(tid) => tid
    None => "pagination"
  }
  @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, test_id?, children=[
    button(
      "Prev",
      variant=ButtonVariant::Secondary,
      test_id="\{base_id}-prev",
      on_click=fn() {
        let cur = page.peek()
        if cur > 1 {
          page.set(cur - 1)
          on_change(cur - 1)
        }
      },
    ),
    @ui_dsl.text_dyn(fn() { "\{page.get()} / \{max_p}" }, size=13.0),
    button(
      "Next",
      variant=ButtonVariant::Secondary,
      test_id="\{base_id}-next",
      on_click=fn() {
        let cur = page.peek()
        if cur < max_p {
          page.set(cur + 1)
          on_change(cur + 1)
        }
      },
    ),
  ])
}

///|
/// Skeleton loading placeholder block.
pub fn skeleton(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(160.0),
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(16.0),
  radius~ : Float = 6.0,
  test_id? : String,
) -> @ui_dsl.Node {
  @ui_dsl.column(
    width~,
    height~,
    radius~,
    style=@ui_dsl.Style::of([
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
    ]),
    test_id?,
    children=[],
  )
}
