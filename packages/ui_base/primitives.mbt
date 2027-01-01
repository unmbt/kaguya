///|
/// Zero-style headless button behavior primitive.
/// Attaches `A11yRole::Button`, focusable/disabled/destructive state bits, click activation,
/// and optional Enter/Space keyboard activation onto any caller-rendered `Node` without
/// imposing any visual styles (colors, radii, borders, or shadows).
pub fn headless_button(
  node : @ui_dsl.Node,
  label : String,
  disabled~ : Bool = false,
  destructive~ : Bool = false,
  bind_keyboard~ : Bool = true,
  on_press~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let mut state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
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
  if !disabled {
    let handler_id = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          on_press()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            on_press()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler_id,
    )
    if bind_keyboard {
      @ui_protocol.emit_bind_event(
        node.id(),
        @ui_protocol.EventKind::KeyDown,
        handler_id,
      )
    }
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler_id) })
  }
  node
}

///|
/// Zero-style headless switch behavior primitive supporting controlled (`checked`) or
/// uncontrolled (`default_checked`) state, `A11yRole::Switch` + `A11Y_STATE_CHECKED`,
/// pointer click, and `Enter`/`Space` toggling.
pub fn headless_switch(
  checked? : @ui_reactive.Signal[Bool],
  default_checked~ : Bool = false,
  label~ : String = "",
  disabled~ : Bool = false,
  on_change~ : (Bool) -> Unit = fn(_) {  },
  render~ : (@ui_reactive.Signal[Bool]) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let sig = match checked {
    Some(s) => s
    None => @ui_reactive.use_signal(default_checked)
  }
  let node = render(sig)
  let _ = @ui_reactive.use_effect(fn() {
    let on = sig.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if on {
      bits = bits | @ui_protocol.A11Y_STATE_CHECKED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::Switch),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: Some(if on { "true" } else { "false" }),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let toggle = fn() {
      let next = !sig.peek()
      sig.set(next)
      on_change(next)
    }
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          toggle()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            toggle()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }
  node
}

///|
/// State bundle passed to `headless_select` trigger and menu renderers.
pub struct HeadlessSelectState {
  selected : @ui_reactive.Signal[String]
  open : @ui_reactive.Signal[Bool]
  highlighted_index : @ui_reactive.Signal[Int32]
  options : Array[(String, String)]
  disabled : Bool
  on_change : (String) -> Unit
}

///|
/// Select the option at `index`, close the popup, and invoke `on_change`.
pub fn HeadlessSelectState::choose_index(
  self : HeadlessSelectState,
  index : Int32,
) -> Unit {
  if self.disabled || index < 0 || index >= self.options.length() {
    return
  }
  let (val, _) = self.options[index]
  self.selected.set(val)
  self.highlighted_index.set(index)
  self.open.set(false)
  (self.on_change)(val)
}

///|
/// Handle a keyboard press on the select trigger or menu (`ArrowUp`/`Down`/`Home`/`End`/`Enter`/`Space`/`Escape`).
pub fn HeadlessSelectState::handle_key(
  self : HeadlessSelectState,
  key_code : UInt32,
) -> Bool {
  if self.disabled {
    return false
  }
  let n = self.options.length()
  match
    handle_roving_key(
      key_code,
      self.highlighted_index.peek(),
      n,
      orientation=NavOrientation::Vertical,
      wrap=true,
    ) {
    RovingKeyAction::Dismiss => {
      self.open.set(false)
      true
    }
    RovingKeyAction::MoveTo(idx) => {
      self.highlighted_index.set(idx)
      if !self.open.peek() {
        self.open.set(true)
      }
      true
    }
    RovingKeyAction::Activate(idx) => {
      if self.open.peek() {
        self.choose_index(idx)
      } else {
        self.open.set(true)
      }
      true
    }
    RovingKeyAction::Ignored => false
  }
}

///|
/// Zero-style headless select primitive wiring `A11yRole::ComboBox`, open/close toggling,
/// roving Arrow/Home/End/Enter/Escape keyboard navigation, and reactive selection semantics.
pub fn headless_select(
  selected? : @ui_reactive.Signal[String],
  default_value~ : String = "",
  options : Array[(String, String)],
  label~ : String = "",
  disabled~ : Bool = false,
  on_change~ : (String) -> Unit = fn(_) {  },
  render_trigger~ : (HeadlessSelectState) -> @ui_dsl.Node,
  render_menu~ : (HeadlessSelectState) -> @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let sel_sig = match selected {
    Some(s) => s
    None => @ui_reactive.use_signal(default_value)
  }
  let open_sig = @ui_reactive.use_signal(false)
  let mut init_idx = 0
  for i in 0..<options.length() {
    if options[i].0 == sel_sig.peek() {
      init_idx = i
      break
    }
  }
  let state : HeadlessSelectState = {
    selected: sel_sig,
    open: open_sig,
    highlighted_index: @ui_reactive.use_signal(init_idx),
    options,
    disabled,
    on_change,
  }
  let trigger = render_trigger(state)
  let _ = @ui_reactive.use_effect(fn() {
    let cur = sel_sig.get()
    let is_open = open_sig.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: Some(cur),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open_sig.set(!open_sig.peek())
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) => ignore(state.handle_key(key_code))
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }
  let menu_host = @ui_dsl.show(fn() { open_sig.get() }, fn() {
    render_menu(state)
  })
  @ui_dsl.column(test_id?, children=[trigger, menu_host])
}

///|
/// Zero-style headless modal dialog behavior primitive managing open visibility,
/// `A11yRole::Dialog` semantics, `Escape`-to-close, and an integrated `FocusTrapState`.
pub fn headless_dialog(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "",
  focus_trap? : FocusTrapState,
  on_close~ : () -> Unit = fn() {  },
  render~ : (FocusTrapState, () -> Unit) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let trap = match focus_trap {
    Some(t) => t
    None => FocusTrapState::new()
  }
  let close = fn() {
    let _ = trap.deactivate()
    open.set(false)
    on_close()
  }
  @ui_dsl.show(fn() { open.get() }, fn() {
    trap.activate()
    @ui_reactive.on_cleanup(fn() { let _ = trap.deactivate() })
    let dialog_node = render(trap, close)
    @ui_protocol.emit_set_semantics(dialog_node.id(), {
      role: Some(@ui_protocol.A11yRole::Dialog),
      label: if title.length() > 0 {
        Some(title)
      } else {
        None
      },
      value: None,
      description: None,
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    })
    let key_handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ESCAPE {
            close()
          } else {
            ignore(trap.handle_tab(key_code, modifiers))
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      dialog_node.id(),
      @ui_protocol.EventKind::KeyDown,
      key_handler,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(key_handler)
    })
    dialog_node
  })
}

///|
/// Zero-style headless popover primitive linking a trigger button with a conditionally
/// mounted floating content node (`A11Y_STATE_EXPANDED` + `Escape` dismissal).
pub fn headless_popover(
  open? : @ui_reactive.Signal[Bool],
  default_open~ : Bool = false,
  label~ : String = "",
  on_open_change~ : (Bool) -> Unit = fn(_) {  },
  exit_transition? : @ui_protocol.Transition,
  exit_opacity~ : Float = 0.0,
  exit_tx~ : Float = 0.0,
  exit_ty~ : Float = 0.0,
  exit_sx~ : Float = 1.0,
  exit_sy~ : Float = 1.0,
  render_trigger~ : (@ui_reactive.Signal[Bool], () -> Unit) -> @ui_dsl.Node,
  render_content~ : (() -> Unit) -> @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let open_sig = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(default_open)
  }
  let set_open = fn(next : Bool) {
    if open_sig.peek() != next {
      open_sig.set(next)
      on_open_change(next)
    }
  }
  let toggle = fn() { set_open(!open_sig.peek()) }
  let close = fn() { set_open(false) }
  let trigger = render_trigger(open_sig, toggle)
  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open_sig.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::Button),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: None,
      description: None,
      state_bits: Some(bits),
    })
  })
  let trigger_handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        toggle()
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) =>
        if key_code == @ui_protocol.KEY_ENTER ||
          key_code == @ui_protocol.KEY_SPACE {
          toggle()
        } else if key_code == @ui_protocol.KEY_ESCAPE {
          close()
        }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    trigger.id(),
    @ui_protocol.EventKind::Click,
    trigger_handler,
  )
  @ui_protocol.emit_bind_event(
    trigger.id(),
    @ui_protocol.EventKind::KeyDown,
    trigger_handler,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(trigger_handler)
  })
  let content_host = @ui_dsl.show(
    fn() { open_sig.get() },
    exit_transition?,
    exit_opacity~,
    exit_tx~,
    exit_ty~,
    exit_sx~,
    exit_sy~,
    fn() {
      let node = render_content(close)
      let esc_handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) => if key_code == @ui_protocol.KEY_ESCAPE { close() }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        node.id(),
        @ui_protocol.EventKind::KeyDown,
        esc_handler,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(esc_handler)
      })
      node
    },
  )
  @ui_dsl.column(test_id?, children=[trigger, content_host])
}

///|
/// Descriptor for a single tab in `headless_tabs`.
pub(all) struct HeadlessTabSpec {
  id : String
  label : String
}

///|
/// Zero-style headless tabs primitive providing `A11yRole::TabList` + `A11yRole::Tab` semantics,
/// `A11Y_STATE_SELECTED`, and `ArrowLeft`/`ArrowRight`/`Home`/`End`/`Enter`/`Space` roving navigation.
pub fn headless_tabs(
  active? : @ui_reactive.Signal[String],
  default_tab~ : String = "",
  specs : Array[HeadlessTabSpec],
  orientation~ : NavOrientation = NavOrientation::Horizontal,
  on_change~ : (String) -> Unit = fn(_) {  },
  render_tab~ : (HeadlessTabSpec, () -> Bool) -> @ui_dsl.Node,
  render_panel~ : (String) -> @ui_dsl.Node,
  render_list~ : (Array[@ui_dsl.Node]) -> @ui_dsl.Node = fn(tabs) {
    @ui_dsl.row(children=tabs)
  },
  test_id? : String,
) -> @ui_dsl.Node {
  let initial = if default_tab.length() > 0 {
    default_tab
  } else if specs.length() > 0 {
    specs[0].id
  } else {
    ""
  }
  let active_sig = match active {
    Some(s) => s
    None => @ui_reactive.use_signal(initial)
  }
  let n = specs.length()
  let select_idx = fn(idx : Int32) {
    if idx >= 0 && idx < n {
      let id = specs[idx].id
      active_sig.set(id)
      on_change(id)
    }
  }
  let tab_nodes : Array[@ui_dsl.Node] = []
  let panels : Array[@ui_dsl.Node] = []
  for idx in 0..<n {
    let spec = specs[idx]
    let tid = spec.id
    let tab_node = render_tab(spec, fn() { active_sig.get() == tid })
    let _ = @ui_reactive.use_effect(fn() {
      let is_sel = active_sig.get() == tid
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if is_sel {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(tab_node.id(), {
        role: Some(@ui_protocol.A11yRole::Tab),
        label: Some(spec.label),
        value: Some(tid),
        description: None,
        state_bits: Some(bits),
      })
    })
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          select_idx(idx)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          match handle_roving_key(key_code, idx, n, orientation~, wrap=true) {
            RovingKeyAction::MoveTo(next) | RovingKeyAction::Activate(next) =>
              select_idx(next)
            _ => ()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      tab_node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      tab_node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
    tab_nodes.push(tab_node)
    panels.push(
      @ui_dsl.show(fn() { active_sig.get() == tid }, fn() { render_panel(tid) }),
    )
  }
  let tablist = render_list(tab_nodes)
  @ui_protocol.emit_set_semantics(tablist.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::TabList),
  })
  let panel_host = @ui_dsl.column(children=panels)
  @ui_dsl.column(test_id?, children=[tablist, panel_host])
}

///|
/// Descriptor for a single item in `headless_menu`.
pub(all) struct HeadlessMenuItem {
  id : String
  label : String
  disabled : Bool
}

///|
/// Zero-style headless menu primitive (`A11yRole::Menu` / `MenuItem`) supporting
/// `ArrowUp`/`ArrowDown`/`Home`/`End`/`Enter`/`Space`/`Escape` navigation.
pub fn headless_menu(
  open : @ui_reactive.Signal[Bool],
  items : Array[HeadlessMenuItem],
  label~ : String = "Menu",
  non_closing_ids~ : Array[String] = [],
  on_select~ : (String) -> Unit = fn(_) {  },
  exit_transition? : @ui_protocol.Transition,
  exit_opacity~ : Float = 0.0,
  exit_tx~ : Float = 0.0,
  exit_ty~ : Float = 0.0,
  exit_sx~ : Float = 1.0,
  exit_sy~ : Float = 1.0,
  render_item~ : (HeadlessMenuItem, () -> Bool) -> @ui_dsl.Node,
  render_container~ : (Array[@ui_dsl.Node]) -> @ui_dsl.Node = fn(children) {
    @ui_dsl.column(children~)
  },
) -> @ui_dsl.Node {
  let active_idx = @ui_reactive.use_signal(0)
  let n = items.length()
  let is_dis = fn(i : Int32) -> Bool { i < 0 || i >= n || items[i].disabled }
  let activate = fn(idx : Int32) {
    if idx >= 0 && idx < n && !items[idx].disabled {
      let id = items[idx].id
      if !non_closing_ids.contains(id) {
        open.set(false)
      }
      on_select(id)
    }
  }
  @ui_dsl.show(
    fn() { open.get() },
    exit_transition?,
    exit_opacity~,
    exit_tx~,
    exit_ty~,
    exit_sx~,
    exit_sy~,
    fn() {
      let nodes : Array[@ui_dsl.Node] = []
      for idx in 0..<n {
        let item = items[idx]
        let node = render_item(item, fn() { active_idx.get() == idx })
        let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
        if item.disabled {
          bits = bits | @ui_protocol.A11Y_STATE_DISABLED
        }
        @ui_protocol.emit_set_semantics(node.id(), {
          role: Some(@ui_protocol.A11yRole::MenuItem),
          label: Some(item.label),
          value: Some(item.id),
          description: None,
          state_bits: Some(bits),
        })
        if !item.disabled {
          let handler = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::Click,
                ..
              ) => activate(idx)
              @ui_protocol.EventFrame::Key(
                kind=@ui_protocol.EventKind::KeyDown,
                key_code~,
                ..
              ) =>
                match
                  handle_roving_key(
                    key_code,
                    idx,
                    n,
                    orientation=NavOrientation::Vertical,
                    wrap=true,
                  ) {
                  RovingKeyAction::MoveTo(next) => {
                    let delta = if key_code == @ui_protocol.KEY_UP {
                      -1
                    } else {
                      1
                    }
                    if is_dis(next) {
                      active_idx.set(roving_next_enabled(idx, n, delta, is_dis))
                    } else {
                      active_idx.set(next)
                    }
                  }
                  RovingKeyAction::Activate(cur) => activate(cur)
                  RovingKeyAction::Dismiss => open.set(false)
                  RovingKeyAction::Ignored => ()
                }
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            node.id(),
            @ui_protocol.EventKind::Click,
            handler,
          )
          @ui_protocol.emit_bind_event(
            node.id(),
            @ui_protocol.EventKind::KeyDown,
            handler,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(handler)
          })
        }
        nodes.push(node)
      }
      let container = render_container(nodes)
      @ui_protocol.emit_set_semantics(container.id(), {
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(label),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      container
    },
  )
}

///|
/// Flat tree node descriptor for `headless_tree` (caller supplies pre-ordered visible or nested items).
#derive(Eq, Debug)
pub(all) struct HeadlessTreeItem {
  id : String
  label : String
  depth : Int32
  has_children : Bool
}

///|
/// Zero-style headless tree primitive supporting selection, expand/collapse state, and
/// WAI-ARIA tree keyboard navigation (`ArrowUp`/`ArrowDown` move, `ArrowRight` expand,
/// `ArrowLeft` collapse, `Home`/`End`, `Enter`/`Space` select/toggle).
pub fn headless_tree(
  items : Array[HeadlessTreeItem],
  selected? : @ui_reactive.Signal[String],
  expanded? : @ui_reactive.Signal[Array[String]],
  disabled_ids~ : Array[String] = [],
  label~ : String = "Tree",
  on_select~ : (String) -> Unit = fn(_) {  },
  on_toggle_expand~ : (String, Bool) -> Unit = fn(_, _) {  },
  render_item~ : (HeadlessTreeItem, () -> Bool, () -> Bool) -> @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let sel_sig = match selected {
    Some(s) => s
    None =>
      @ui_reactive.use_signal(if items.length() > 0 { items[0].id } else { "" })
  }
  let exp_sig = match expanded {
    Some(e) => e
    None => @ui_reactive.use_signal([])
  }
  let is_expanded_id = fn(arr : Array[String], id : String) -> Bool {
    for x in arr {
      if x == id {
        return true
      }
    }
    false
  }
  let set_expanded = fn(id : String, expand : Bool) {
    let cur = exp_sig.peek()
    let already = is_expanded_id(cur, id)
    if expand && !already {
      let next = cur.copy()
      next.push(id)
      exp_sig.set(next)
      on_toggle_expand(id, true)
    } else if !expand && already {
      let next : Array[String] = []
      for x in cur {
        if x != id {
          next.push(x)
        }
      }
      exp_sig.set(next)
      on_toggle_expand(id, false)
    }
  }
  let n = items.length()
  let ancestors : Array[Array[String]] = Array(capacity=n)
  let stack : Array[(Int32, String)] = []
  for idx in 0..<n {
    let item = items[idx]
    while stack.length() > 0 && stack[stack.length() - 1].0 >= item.depth {
      let _ = stack.pop()
    }
    let anc : Array[String] = Array(capacity=stack.length())
    for entry in stack {
      anc.push(entry.1)
    }
    ancestors.push(anc)
    stack.push((item.depth, item.id))
  }
  let all_ancestors_expanded = fn(
    anc : Array[String],
    exp : Array[String],
  ) -> Bool {
    for anc_id in anc {
      if !is_expanded_id(exp, anc_id) {
        return false
      }
    }
    true
  }
  let mount_item = fn(idx : Int32) -> @ui_dsl.Node {
    let item = items[idx]
    let tid = item.id
    let is_disabled = disabled_ids.contains(tid)
    let node = render_item(item, fn() { sel_sig.get() == tid }, fn() {
      is_expanded_id(exp_sig.get(), tid)
    })
    let _ = @ui_reactive.use_effect(fn() {
      let is_sel = sel_sig.get() == tid
      let is_exp = is_expanded_id(exp_sig.get(), tid)
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if is_disabled {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if is_sel {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      if item.has_children && is_exp {
        bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
      }
      @ui_protocol.emit_set_semantics(node.id(), {
        role: Some(@ui_protocol.A11yRole::ListItem),
        label: Some(item.label),
        value: Some(tid),
        description: None,
        state_bits: Some(bits),
      })
    })
    if !is_disabled {
      let handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => {
            sel_sig.set(tid)
            on_select(tid)
            if item.has_children {
              set_expanded(tid, !is_expanded_id(exp_sig.peek(), tid))
            }
          }
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_RIGHT && item.has_children {
              set_expanded(tid, true)
            } else if key_code == @ui_protocol.KEY_LEFT && item.has_children {
              set_expanded(tid, false)
            } else {
              let cur_exp = exp_sig.peek()
              let visible_indices : Array[Int32] = []
              let mut vis_pos = 0
              for j in 0..<n {
                if !disabled_ids.contains(items[j].id) &&
                  all_ancestors_expanded(ancestors[j], cur_exp) {
                  if j == idx {
                    vis_pos = visible_indices.length()
                  }
                  visible_indices.push(j)
                }
              }
              match
                handle_roving_key(
                  key_code,
                  vis_pos,
                  visible_indices.length(),
                  orientation=NavOrientation::Vertical,
                  wrap=false,
                ) {
                RovingKeyAction::MoveTo(next_vis) =>
                  if next_vis >= 0 && next_vis < visible_indices.length() {
                    let next_id = items[visible_indices[next_vis]].id
                    sel_sig.set(next_id)
                    on_select(next_id)
                  }
                RovingKeyAction::Activate(_) => {
                  sel_sig.set(tid)
                  on_select(tid)
                  if item.has_children {
                    set_expanded(tid, !is_expanded_id(exp_sig.peek(), tid))
                  }
                }
                _ => ()
              }
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        node.id(),
        @ui_protocol.EventKind::Click,
        handler,
      )
      @ui_protocol.emit_bind_event(
        node.id(),
        @ui_protocol.EventKind::KeyDown,
        handler,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
    }
    node
  }
  let nodes : Array[@ui_dsl.Node] = Array(capacity=n)
  for idx in 0..<n {
    let anc = ancestors[idx]
    if anc.length() == 0 {
      nodes.push(mount_item(idx))
    } else {
      nodes.push(
        @ui_dsl.show(fn() { all_ancestors_expanded(anc, exp_sig.get()) }, fn() {
          mount_item(idx)
        }),
      )
    }
  }
  let container = @ui_dsl.column(test_id?, children=nodes)
  @ui_protocol.emit_set_semantics(container.id(), {
    role: Some(@ui_protocol.A11yRole::List),
    label: Some(label),
    value: None,
    description: None,
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  container
}
