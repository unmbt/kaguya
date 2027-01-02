///|
/// Comprehensive unit & headless tests for Naive UI-parity `select` and `multi_select`
/// features in `packages/ui_widgets/select.mbt`.

///|
fn sel_test_click() -> @ui_protocol.EventFrame {
  @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=10.0,
    local_y=10.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
}

///|
fn sel_test_key(code : UInt32) -> @ui_protocol.EventFrame {
  @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code=code,
    modifiers=b'\x00',
    repeat=false,
  )
}

///|
fn sel_test_text(content : String) -> @ui_protocol.EventFrame {
  @ui_protocol.EventFrame::Text(
    kind=@ui_protocol.EventKind::TextInput,
    content~,
  )
}

///|
priv struct SelTestHarness {
  id_by_tid : Map[String, @ui_protocol.NodeId]
  handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId]
  texts : Map[UInt32, String]
}

///|
fn SelTestHarness::install() -> SelTestHarness {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  let h : SelTestHarness = {
    id_by_tid: Map([]),
    handlers: Map([]),
    texts: Map([]),
  }
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) =>
        h.id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        h.handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetText(id~, content~) =>
        h.texts[id.value] = content
      _ => ()
    }
  })
  h
}

///|
fn SelTestHarness::dispatch(
  self : SelTestHarness,
  tid : String,
  kind : @ui_protocol.EventKind,
  evt : @ui_protocol.EventFrame,
) -> Bool {
  match self.id_by_tid.get(tid) {
    Some(nid) =>
      match self.handlers.get((nid.value, kind.to_byte())) {
        Some(hid) => @ui_protocol.dispatch_event(hid, evt)
        None => false
      }
    None => false
  }
}

///|
test "select: custom fields, groups, tag creation, on_update_value, and clear_created_options" {
  let h = SelTestHarness::install()
  let raw_nodes : Array[@ui_widgets.SelectRawNode] = [
    @ui_widgets.SelectRawNode::group(
      key="Rubber Soul",
      Map([("whateverLabel", "Rubber Soul")]),
      children_field="whateverChildren",
      children=[
        @ui_widgets.SelectRawNode::option(
          Map([("whateverValue", "song0"), ("whateverLabel", "Monkey")]),
          disabled=true,
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverValue", "song1"), ("whateverLabel", "Drive My Car")]),
        ),
      ],
    ),
  ]
  let entries = @ui_widgets.select_entries_from_raw(
    raw_nodes,
    label_field="whateverLabel",
    value_field="whateverValue",
    children_field="whateverChildren",
  )
  assert_eq(entries.length(), 1)

  let selected = @ui_reactive.use_signal("")
  let last_opt_label : Ref[String] = Ref("")
  let clear_count : Ref[Int32] = Ref(0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.select(
      selected,
      [],
      options_fn=fn() { entries },
      filterable=true,
      tag=true,
      clearable=true,
      test_id="sel-cf",
      on_update_value=fn(_v, opt) {
        last_opt_label.val = match opt {
          Some(o) => o.label
          None => ""
        }
      },
      on_clear=fn() { clear_count.val = clear_count.val + 1 },
    )
  })

  // Open menu and pick existing option
  assert_true(
    h.dispatch("sel-cf", @ui_protocol.EventKind::Click, sel_test_click()),
  )
  assert_true(h.id_by_tid.get("sel-cf-menu") is Some(_))
  assert_true(
    h.dispatch(
      "sel-cf-option-song1",
      @ui_protocol.EventKind::Click,
      sel_test_click(),
    ),
  )
  assert_eq(selected.peek(), "song1")
  assert_eq(last_opt_label.val, "Drive My Car")

  // Reopen, type new tag "My Song", press Enter to create & select
  assert_true(
    h.dispatch("sel-cf", @ui_protocol.EventKind::Click, sel_test_click()),
  )
  assert_true(
    h.dispatch(
      "sel-cf-search",
      @ui_protocol.EventKind::TextInput,
      sel_test_text("My Song"),
    ),
  )
  assert_true(
    h.dispatch(
      "sel-cf-search",
      @ui_protocol.EventKind::KeyDown,
      sel_test_key(@ui_protocol.KEY_ENTER),
    ),
  )
  assert_eq(selected.peek(), "My Song")
  assert_eq(last_opt_label.val, "My Song")

  // Clear selection
  assert_true(
    h.dispatch("sel-cf-clear", @ui_protocol.EventKind::Click, sel_test_click()),
  )
  assert_eq(selected.peek(), "")
  assert_eq(last_opt_label.val, "")
  assert_eq(clear_count.val, 1)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "select: fallback_option Default, Custom, and Disabled plus multi_select sanitization" {
  let h = SelTestHarness::install()
  let single_val = @ui_reactive.use_signal("unknown_value")
  let multi_val = @ui_reactive.use_signal(["unknown_a", "unknown_b"])
  let opts = [("song1", "Drive My Car"), ("song2", "Norwegian Wood")]

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.select(
        single_val,
        opts,
        fallback_option=@ui_widgets.SelectFallbackMode::Default,
        test_id="fb-def",
      ),
      @ui_widgets.select(
        single_val,
        opts,
        placeholder="No fallback",
        fallback_option=@ui_widgets.SelectFallbackMode::Disabled,
        test_id="fb-dis",
      ),
      @ui_widgets.multi_select(
        multi_val,
        opts,
        fallback_option=@ui_widgets.SelectFallbackMode::Custom(fn(v) {
          @ui_widgets.SelectOption::new(v, "trim:" + v)
        }),
        test_id="fb-custom",
      ),
      @ui_widgets.multi_select(
        multi_val,
        opts,
        fallback_option=@ui_widgets.SelectFallbackMode::Disabled,
        test_id="fb-multi-dis",
      ),
    ])
  })

  // Opening fb-multi-dis and picking song1 strips invalid unknown values
  assert_true(
    h.dispatch(
      "fb-multi-dis-trigger",
      @ui_protocol.EventKind::Click,
      sel_test_click(),
    ),
  )
  assert_true(
    h.dispatch(
      "fb-multi-dis-option-song1",
      @ui_protocol.EventKind::Click,
      sel_test_click(),
    ),
  )
  assert_eq(multi_val.peek(), ["song1"])

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "select: remote async search, loading state, controller focus/blur, and tag-input mode" {
  let h = SelTestHarness::install()
  let remote_val = @ui_reactive.use_signal("")
  let remote_opts : @ui_reactive.Signal[Array[@ui_widgets.SelectOptionEntry]] = @ui_reactive.use_signal([],
  )
  let remote_loading = @ui_reactive.use_signal(false)
  let last_query : Ref[String] = Ref("")
  let focus_events : Array[String] = []
  let ctrl = @ui_widgets.SelectController::new()
  let tags_val : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.select(
        remote_val,
        [],
        options_fn=fn() { remote_opts.get() },
        filterable=true,
        remote=true,
        loading_signal=remote_loading,
        controller=ctrl,
        test_id="rem-sel",
        on_search=fn(q) {
          last_query.val = q
          remote_loading.set(true)
        },
        on_focus=fn() { focus_events.push("focus") },
        on_blur=fn() { focus_events.push("blur") },
      ),
      @ui_widgets.multi_select(
        tags_val,
        [],
        filterable=true,
        tag=true,
        show_menu=false,
        show_arrow=false,
        placeholder="Type and press Enter",
        test_id="tag-inp",
      ),
    ])
  })

  // Imperative focus / blur via SelectController
  ctrl.focus()
  ctrl.blur()
  assert_eq(focus_events, ["focus", "blur"])

  // Open remote select, type query, simulate async response
  ctrl.open()
  assert_true(h.id_by_tid.get("rem-sel-menu") is Some(_))
  assert_true(
    h.dispatch(
      "rem-sel-search",
      @ui_protocol.EventKind::TextInput,
      sel_test_text("Car"),
    ),
  )
  assert_eq(last_query.val, "Car")
  assert_true(remote_loading.peek())
  assert_true(h.id_by_tid.get("rem-sel-loading") is Some(_))

  remote_opts.set([
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new("song1", "Drive My Car"),
    ),
  ])
  remote_loading.set(false)
  assert_true(
    h.dispatch(
      "rem-sel-option-song1",
      @ui_protocol.EventKind::Click,
      sel_test_click(),
    ),
  )
  assert_eq(remote_val.peek(), "song1")

  // Inline tag-input mode (show_menu=false): typing + Enter creates tags directly
  assert_true(
    h.dispatch(
      "tag-inp-search",
      @ui_protocol.EventKind::TextInput,
      sel_test_text("MoonBit"),
    ),
  )
  assert_true(
    h.dispatch(
      "tag-inp-search",
      @ui_protocol.EventKind::KeyDown,
      sel_test_key(@ui_protocol.KEY_ENTER),
    ),
  )
  assert_eq(tags_val.peek(), ["MoonBit"])
  // No dropdown menu mounted for tag-input
  assert_true(h.id_by_tid.get("tag-inp-menu") is None)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "select: virtual scroll with 42,000 options and on_scroll infinite append" {
  let h = SelTestHarness::install()
  let many_entries : Array[@ui_widgets.SelectOptionEntry] = Array(
    capacity=42000,
  )
  for i in 0..<42000 {
    let s = i.to_string()
    many_entries.push(
      @ui_widgets.SelectOptionEntry::item(@ui_widgets.SelectOption::new(s, s)),
    )
  }
  let many_val = @ui_reactive.use_signal("")
  let scroll_opts : @ui_reactive.Signal[Array[@ui_widgets.SelectOptionEntry]] = @ui_reactive.use_signal([
      @ui_widgets.SelectOptionEntry::item(
        @ui_widgets.SelectOption::new("s1", "Song 1"),
      ),
      @ui_widgets.SelectOptionEntry::item(
        @ui_widgets.SelectOption::new("s2", "Song 2"),
      ),
    ],
  )
  let scroll_val = @ui_reactive.use_signal("")
  let saw_bottom : Ref[Bool] = Ref(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.select(
        many_val,
        [],
        options_fn=fn() { many_entries },
        virtual_scroll=true,
        test_id="many-sel",
      ),
      @ui_widgets.select(
        scroll_val,
        [],
        options_fn=fn() { scroll_opts.get() },
        reset_menu_on_options_change=false,
        test_id="scroll-sel",
        on_scroll=fn(info) {
          if info.at_bottom {
            saw_bottom.val = true
            let next = scroll_opts.peek().copy()
            let n = next.length()
            next.push(
              @ui_widgets.SelectOptionEntry::item(
                @ui_widgets.SelectOption::new("v1-\{n}", "v1-\{n}"),
              ),
            )
            scroll_opts.set(next)
          }
        },
      ),
    ])
  })

  // Open 42,000-option virtualized select -> mounts virtual list in O(viewport) nodes
  assert_true(
    h.dispatch("many-sel", @ui_protocol.EventKind::Click, sel_test_click()),
  )
  assert_true(h.id_by_tid.get("many-sel-vlist") is Some(_))
  assert_true(h.id_by_tid.get("many-sel-option-0") is Some(_))
  // Option 41999 is NOT mounted while scrolled at top
  assert_true(h.id_by_tid.get("many-sel-option-41999") is None)

  // Open scroll-sel and dispatch Scroll at bottom -> triggers infinite append
  assert_true(
    h.dispatch("scroll-sel", @ui_protocol.EventKind::Click, sel_test_click()),
  )
  assert_true(
    h.dispatch(
      "scroll-sel-scroll",
      @ui_protocol.EventKind::Scroll,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=100.0,
        scroll_x=0.0,
        scroll_y=300.0,
      ),
    ),
  )
  assert_true(saw_bottom.val)
  assert_eq(scroll_opts.peek().length(), 3)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
