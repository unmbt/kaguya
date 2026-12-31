///|
fn fw_click_event(
  local_x~ : Float = 10.0,
  local_y~ : Float = 10.0,
) -> @ui_protocol.EventFrame {
  @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=local_x,
    y=local_y,
    local_x~,
    local_y~,
    button=b'\x00',
    modifiers=b'\x00',
  )
}

///|
fn fw_key_event(
  key_code : UInt32,
  modifiers~ : Byte = b'\x00',
) -> @ui_protocol.EventFrame {
  @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code~,
    modifiers~,
    repeat=false,
  )
}

///|
priv struct FwHarness {
  id_by_tid : Map[String, @ui_protocol.NodeId]
  handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId]
  roles : Map[UInt32, @ui_protocol.A11yRole]
  texts : Map[UInt32, String]
  transforms : Map[UInt32, @ui_protocol.Transform2D]
}

///|
fn FwHarness::install() -> FwHarness {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()
  let h : FwHarness = {
    id_by_tid: Map([]),
    handlers: Map([]),
    roles: Map([]),
    texts: Map([]),
    transforms: Map([]),
  }
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) =>
        h.id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        h.handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.role is Some(r) {
          h.roles[id.value] = r
        }
      @ui_protocol.Command::SetText(id~, content~) =>
        h.texts[id.value] = content
      @ui_protocol.Command::SetTransform(id~, transform~) =>
        h.transforms[id.value] = transform
      _ => ()
    }
  })
  h
}

///|
fn FwHarness::dispatch(
  self : FwHarness,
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
fn FwHarness::cleanup() -> Unit {
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "form_widgets: textarea autosize, max_length, live counter, undo/redo, and Ctrl+Enter submit" {
  let h = FwHarness::install()
  let val = @ui_reactive.use_signal("")
  let last_changed = Ref("")
  let last_submitted = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.textarea(
      val,
      placeholder="Write bio...",
      autosize=true,
      min_rows=2,
      max_rows=5,
      max_length=12,
      show_count=true,
      test_id="ta-bio",
      on_change=fn(s) { last_changed.val = s },
      on_submit=fn(s) { last_submitted.val = s },
    )
  })

  guard h.id_by_tid.get("ta-bio") is Some(ta_id) else {
    fail("expected ta-bio node")
  }
  assert_eq(
    h.roles.get(ta_id.value),
    Some(@ui_protocol.A11yRole::MultilineTextInput),
  )

  // Type text exceeding max_length (12 chars) -> truncated cleanly
  assert_true(
    h.dispatch(
      "ta-bio",
      @ui_protocol.EventKind::TextInput,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="Hello World!!!",
      ),
    ),
  )
  assert_eq(val.peek(), "Hello World!")
  assert_eq(last_changed.val, "Hello World!")

  // Live counter reflects 12 / 12
  guard h.id_by_tid.get("ta-bio-count") is Some(cnt_id) else {
    fail("expected ta-bio-count")
  }
  assert_eq(h.texts.get(cnt_id.value), Some("12 / 12"))

  // Backspace + Enter newline + Ctrl+Z undo + Ctrl+Y redo
  assert_true(
    h.dispatch(
      "ta-bio",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_BACKSPACE),
    ),
  )
  assert_eq(val.peek(), "Hello World")
  assert_eq(h.texts.get(cnt_id.value), Some("11 / 12"))

  assert_true(
    h.dispatch(
      "ta-bio",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_ENTER),
    ),
  )
  assert_eq(val.peek(), "Hello World\n")

  // Undo reverts Enter newline
  assert_true(
    h.dispatch(
      "ta-bio",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_Z, modifiers=@ui_protocol.KEY_MOD_CTRL),
    ),
  )
  assert_eq(val.peek(), "Hello World")

  // Redo restores Enter newline
  assert_true(
    h.dispatch(
      "ta-bio",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_Y, modifiers=@ui_protocol.KEY_MOD_CTRL),
    ),
  )
  assert_eq(val.peek(), "Hello World\n")

  // Ctrl+Enter submits
  assert_true(
    h.dispatch(
      "ta-bio",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_ENTER, modifiers=@ui_protocol.KEY_MOD_CTRL),
    ),
  )
  assert_eq(last_submitted.val, "Hello World\n")

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: rate supports half-star clicks, allow_clear, hover preview, and arrow keys" {
  let h = FwHarness::install()
  let rating = @ui_reactive.use_signal(0.0)
  let changed = Ref(-1.0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.rate(
      rating,
      count=5,
      allow_half=true,
      allow_clear=true,
      size=22.0,
      test_id="star-rate",
      on_change=fn(v) { changed.val = v },
    )
  })

  guard h.id_by_tid.get("star-rate") is Some(root_id) else {
    fail("expected star-rate")
  }
  assert_eq(h.roles.get(root_id.value), Some(@ui_protocol.A11yRole::Slider))

  // Click left half of star 3 (box_w = 26.0, local_x = 4.0 < 13.0) -> 2.5
  assert_true(
    h.dispatch(
      "star-rate-star-3",
      @ui_protocol.EventKind::Click,
      fw_click_event(local_x=4.0, local_y=10.0),
    ),
  )
  assert_eq(rating.peek(), 2.5)
  assert_eq(changed.val, 2.5)

  // Click right half of star 4 (local_x = 20.0 >= 13.0) -> 4.0
  assert_true(
    h.dispatch(
      "star-rate-star-4",
      @ui_protocol.EventKind::Click,
      fw_click_event(local_x=20.0, local_y=10.0),
    ),
  )
  assert_eq(rating.peek(), 4.0)

  // Click same rating again -> allow_clear resets to 0.0
  assert_true(
    h.dispatch(
      "star-rate-star-4",
      @ui_protocol.EventKind::Click,
      fw_click_event(local_x=20.0, local_y=10.0),
    ),
  )
  assert_eq(rating.peek(), 0.0)

  // Keyboard navigation: Right (+0.5), End (5.0), Left (-0.5), Home (0.0)
  assert_true(
    h.dispatch(
      "star-rate",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_RIGHT),
    ),
  )
  assert_eq(rating.peek(), 0.5)
  assert_true(
    h.dispatch(
      "star-rate",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_END),
    ),
  )
  assert_eq(rating.peek(), 5.0)
  assert_true(
    h.dispatch(
      "star-rate",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_LEFT),
    ),
  )
  assert_eq(rating.peek(), 4.5)
  assert_true(
    h.dispatch(
      "star-rate",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_HOME),
    ),
  )
  assert_eq(rating.peek(), 0.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: hex_color_picker HSV/Alpha conversion, SV/Hue/Alpha drag, presets, clear, and Esc" {
  // Pure color conversion round-trip checks
  assert_eq(@ui_widgets.hsv_to_rgb(0.0, 1.0, 1.0), (255, 0, 0))
  assert_eq(@ui_widgets.hsv_to_rgb(120.0, 1.0, 1.0), (0, 255, 0))
  assert_eq(@ui_widgets.hsv_to_rgb(240.0, 1.0, 1.0), (0, 0, 255))
  assert_eq(
    @ui_widgets.parse_hex_rgba("#18A058"),
    Some(@ui_protocol.Color::rgb(0x18, 0xA0, 0x58)),
  )
  assert_eq(
    @ui_widgets.parse_hex_rgba("#F0A"),
    Some(@ui_protocol.Color::rgb(0xFF, 0x00, 0xAA)),
  )
  assert_true(@ui_widgets.parse_hex_rgba("#18A05880") is Some(_))
  assert_true(@ui_widgets.parse_hex_rgba("not-a-color") is None)
  assert_eq(
    @ui_widgets.format_hex_rgba(
      @ui_protocol.Color::rgba(0x20, 0x80, 0xF0, 0.5),
      include_alpha=true,
    ),
    "#2080F080",
  )

  let h = FwHarness::install()
  let hex = @ui_reactive.use_signal("#18A058")
  let last_hex = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.hex_color_picker(hex, show_alpha=true, test_id="cp", on_change=fn(
      s,
    ) {
      last_hex.val = s
    })
  })

  // Open popover
  assert_true(
    h.dispatch("cp-trigger", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(h.id_by_tid.get("cp-panel") is Some(_))

  // Click Hue slider at 0.0 -> red (H=0), SV canvas at top-right (S=1, V=1) -> #FF0000
  assert_true(
    h.dispatch(
      "cp-hue-slider",
      @ui_protocol.EventKind::Click,
      fw_click_event(local_x=0.0, local_y=6.0),
    ),
  )
  assert_true(
    h.dispatch(
      "cp-sv-canvas",
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=224.0,
        y=0.0,
        local_x=224.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(hex.peek(), "#FF0000")

  // Drag Alpha slider to 50% -> #RRGGBBAA output
  assert_true(
    h.dispatch(
      "cp-alpha-slider",
      @ui_protocol.EventKind::Click,
      fw_click_event(local_x=112.0, local_y=6.0),
    ),
  )
  assert_eq(hex.peek().length(), 9)
  assert_true(hex.peek().has_prefix("#FF0000"))

  // Click preset 1 (#2080F0)
  assert_true(
    h.dispatch("cp-preset-1", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(hex.peek(), "#2080F0")
  assert_eq(last_hex.val, "#2080F0")

  // Escape closes popover with symmetric exit transition
  assert_true(
    h.dispatch(
      "cp-backdrop",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_ESCAPE),
    ),
  )
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // Reopen & click Clear -> resets to ""
  assert_true(
    h.dispatch("cp-trigger", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(
    h.dispatch("cp-clear", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(hex.peek(), "")

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: upload_dropzone pick, max_files gate, reactive progress updates, and remove" {
  let h = FwHarness::install()
  let files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="f1",
        name="hero.png",
        size_bytes=204800L,
        progress=0.45,
        status=@ui_widgets.UploadFileStatus::Uploading,
      ),
    ],
  )
  let pick_count = Ref(0)
  let removed_id = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.upload_dropzone(
      files,
      accept_hint="PNG / JPG",
      max_files=2,
      test_id="up",
      on_pick=fn() { pick_count.val = pick_count.val + 1 },
      on_remove=fn(id) { removed_id.val = id },
    )
  })

  // Under max_files -> click invokes on_pick
  assert_true(
    h.dispatch("up-area", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(pick_count.val, 1)

  // Update item f1 to Done and add f2 -> reaches max_files=2
  files.set([
    @ui_widgets.UploadFileItem::new(
      id="f1",
      name="hero.png",
      size_bytes=204800L,
      progress=1.0,
      status=@ui_widgets.UploadFileStatus::Done,
    ),
    @ui_widgets.UploadFileItem::new(
      id="f2",
      name="broken.pdf",
      size_bytes=1536000L,
      status=@ui_widgets.UploadFileStatus::Error,
      error_msg="Upload failed",
    ),
  ])

  // At max_files=2 -> clicking area is gated
  assert_true(
    h.dispatch("up-area", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(pick_count.val, 1)

  // Remove f1 -> removes from signal and calls on_remove
  assert_true(
    h.dispatch("up-remove-f1", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(removed_id.val, "f1")
  assert_eq(files.peek().length(), 1)
  assert_eq(files.peek()[0].id, "f2")

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: multi_select tag pills, +N overflow, live search, tag remove, clear, and Esc" {
  let h = FwHarness::install()
  let selected : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let last_sel : Ref[Array[String]] = Ref([])
  let opts : Array[(String, String)] = [
    ("apple", "Apple"),
    ("banana", "Banana"),
    ("cherry", "Cherry"),
    ("date", "Date"),
  ]

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.multi_select(
      selected,
      opts,
      searchable=true,
      max_tag_count=2,
      test_id="ms",
      on_change=fn(arr) { last_sel.val = arr },
    )
  })

  // Open menu
  assert_true(
    h.dispatch("ms-trigger", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(h.id_by_tid.get("ms-menu") is Some(_))

  // Select 3 items -> 2 visible tags + overflow badge (+1)
  assert_true(
    h.dispatch(
      "ms-option-apple",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_true(
    h.dispatch(
      "ms-option-banana",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_true(
    h.dispatch(
      "ms-option-cherry",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(selected.peek(), ["apple", "banana", "cherry"])
  assert_eq(last_sel.val, ["apple", "banana", "cherry"])
  assert_true(h.id_by_tid.get("ms-overflow") is Some(_))

  // Type into live search box
  assert_true(
    h.dispatch(
      "ms-search",
      @ui_protocol.EventKind::TextInput,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="dat",
      ),
    ),
  )
  assert_true(
    h.dispatch(
      "ms-option-date",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(selected.peek().length(), 4)

  // Remove a single tag via pill × button
  assert_true(
    h.dispatch(
      "ms-tag-remove-apple",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(selected.peek(), ["banana", "cherry", "date"])

  // Clear all via clear × button
  assert_true(
    h.dispatch("ms-clear", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(selected.peek().length(), 0)

  // Escape dismisses popup with exit transition
  assert_true(
    h.dispatch(
      "ms-backdrop",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_ESCAPE),
    ),
  )
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: cascader multi-column drilldown, leaf commit, clear, and backdrop dismiss" {
  let h = FwHarness::install()
  let path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let committed : Ref[Array[String]] = Ref([])
  let tree : Array[@ui_widgets.CascaderOption] = [
    @ui_widgets.CascaderOption::new(value="design", label="Design", children=[
      @ui_widgets.CascaderOption::new(value="motion", label="Motion", children=[
        @ui_widgets.CascaderOption::new(value="spring", label="Spring"),
        @ui_widgets.CascaderOption::new(value="tween", label="Tween"),
      ]),
    ]),
    @ui_widgets.CascaderOption::new(
      value="locked",
      label="Locked",
      disabled=true,
    ),
  ]

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.cascader(path, tree, test_id="cas", on_change=fn(p) {
      committed.val = p
    })
  })

  // Open cascader -> column 0 mounts
  assert_true(
    h.dispatch("cas-trigger", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(h.id_by_tid.get("cas-col-0") is Some(_))

  // Click parent "design" -> opens column 1
  assert_true(
    h.dispatch(
      "cas-opt-design",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_true(h.id_by_tid.get("cas-col-1") is Some(_))
  assert_eq(path.peek().length(), 0) // not committed yet

  // Click parent "motion" -> opens column 2
  assert_true(
    h.dispatch(
      "cas-opt-motion",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_true(h.id_by_tid.get("cas-col-2") is Some(_))

  // Click leaf "spring" -> commits full path and closes popover
  assert_true(
    h.dispatch(
      "cas-opt-spring",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(path.peek(), ["design", "motion", "spring"])
  assert_eq(committed.val, ["design", "motion", "spring"])
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // Clear resets path
  assert_true(
    h.dispatch("cas-clear", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(path.peek().length(), 0)

  // Reopen & dismiss via backdrop click
  assert_true(
    h.dispatch("cas-trigger", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(
    h.dispatch("cas-backdrop", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: image_preview zoom/rotate/reset GPU transform and back_top visibility threshold" {
  let h = FwHarness::install()
  let preview_open = @ui_reactive.use_signal(false)
  let closed_count = Ref(0)
  let scroll_y = @ui_reactive.use_signal((0.0 : Float))
  let scrolled_top = Ref(0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.image_preview(
        preview_open,
        title="Wallpaper",
        src_label="4K PNG",
        zoom_step=0.25,
        test_id="imgp",
        on_close=fn() { closed_count.val = closed_count.val + 1 },
        content=fn() { @ui_dsl.text("Preview Canvas") },
      ),
      @ui_widgets.back_top(scroll_y, visibility_height=240.0, test_id="btop", on_click=fn() {
        scrolled_top.val = scrolled_top.val + 1
        scroll_y.set(0.0)
      }),
    ])
  })

  // Initially neither lightbox nor back_top is mounted
  assert_true(h.id_by_tid.get("imgp-stage") is None)
  assert_true(h.id_by_tid.get("btop") is None)

  // Open image_preview
  preview_open.set(true)
  guard h.id_by_tid.get("imgp-stage") is Some(stage_id) else {
    fail("expected imgp-stage")
  }
  guard h.id_by_tid.get("imgp") is Some(dlg_id) else {
    fail("expected imgp dialog")
  }
  assert_eq(h.roles.get(dlg_id.value), Some(@ui_protocol.A11yRole::Dialog))

  // Zoom in (+25% -> 125%) & rotate 90°
  assert_true(
    h.dispatch("imgp-zoom-in", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(
    h.dispatch("imgp-rotate", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  guard h.transforms.get(stage_id.value) is Some(tr1) else {
    fail("expected stage transform")
  }
  assert_eq(tr1.sx, (1.25 : Float))
  assert_true(tr1.rotation > (1.5 : Float) && tr1.rotation < (1.6 : Float))
  guard h.id_by_tid.get("imgp-zoom-label") is Some(z_id) else {
    fail("expected imgp-zoom-label")
  }
  assert_eq(h.texts.get(z_id.value), Some("125%"))

  // Reset restores 100% & 0°
  assert_true(
    h.dispatch("imgp-reset", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  guard h.transforms.get(stage_id.value) is Some(tr2) else {
    fail("expected reset transform")
  }
  assert_eq(tr2.sx, (1.0 : Float))
  assert_eq(tr2.rotation, (0.0 : Float))

  // Esc closes lightbox & triggers exit transition
  assert_true(
    h.dispatch(
      "imgp",
      @ui_protocol.EventKind::KeyDown,
      fw_key_event(@ui_protocol.KEY_ESCAPE),
    ),
  )
  assert_eq(preview_open.peek(), false)
  assert_eq(closed_count.val, 1)
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // Scroll past visibility_height -> back_top mounts; clicking scrolls to 0 and exits
  scroll_y.set(320.0)
  guard h.id_by_tid.get("btop") is Some(bt_id) else {
    fail("expected btop button")
  }
  assert_eq(h.roles.get(bt_id.value), Some(@ui_protocol.A11yRole::Button))
  assert_true(
    h.dispatch("btop", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(scrolled_top.val, 1)
  assert_eq(scroll_y.peek(), (0.0 : Float))
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}
