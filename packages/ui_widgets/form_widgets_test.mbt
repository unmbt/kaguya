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
  bg_colors : Map[UInt32, @ui_protocol.Color]
  opacities : Map[UInt32, Float]
  directions : Map[UInt32, @ui_protocol.Direction]
  node_kinds : Map[UInt32, @ui_protocol.NodeKind]
  last_selection : Ref[(Int32, Int32, Int32)]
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
    bg_colors: Map([]),
    opacities: Map([]),
    directions: Map([]),
    node_kinds: Map([]),
    last_selection: Ref((0, 0, 0)),
  }
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(id~, kind~, ..) =>
        h.node_kinds[id.value] = kind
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
      @ui_protocol.Command::SetTextSelection(caret~, sel_start~, sel_end~, ..) =>
        h.last_selection.val = (caret, sel_start, sel_end)
      @ui_protocol.Command::SetTransform(id~, transform~) =>
        h.transforms[id.value] = transform
      @ui_protocol.Command::SetVisualStyle(id~, style~) => {
        if style.bg_color is Some(bg) {
          h.bg_colors[id.value] = bg
        }
        if style.opacity is Some(op) {
          h.opacities[id.value] = op
        }
      }
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.direction is Some(dir) {
          h.directions[id.value] = dir
        }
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

///|
test "form_widgets: rate star cells use non-focusable Group role and popup panels swallow Click" {
  let h = FwHarness::install()
  let rating = @ui_reactive.use_signal(3.5)
  let hex = @ui_reactive.use_signal("#18A058")
  let sel : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let cas_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.rate(rating, allow_half=true, test_id="rt-a11y"),
      @ui_widgets.hex_color_picker(hex, test_id="hcp-swallow"),
      @ui_widgets.multi_select(sel, [("a", "Alpha")], test_id="ms-swallow"),
      @ui_widgets.cascader(
        cas_path,
        [@ui_widgets.CascaderOption::new(value="x", label="X")],
        test_id="cas-swallow",
      ),
    ])
  })

  // Rate star cells must have A11yRole::Group so Tab does not create N bogus stops
  guard h.id_by_tid.get("rt-a11y-star-1") is Some(star1_id) else {
    fail("expected rt-a11y-star-1")
  }
  assert_eq(h.roles.get(star1_id.value), Some(@ui_protocol.A11yRole::Group))

  // Open popups and verify panels bind Click swallow handlers
  assert_true(
    h.dispatch(
      "hcp-swallow-trigger",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  guard h.id_by_tid.get("hcp-swallow-panel") is Some(hcp_panel) else {
    fail("expected hcp-swallow-panel")
  }
  assert_eq(h.roles.get(hcp_panel.value), Some(@ui_protocol.A11yRole::Group))
  assert_true(
    h.handlers.contains(
      (hcp_panel.value, @ui_protocol.EventKind::Click.to_byte()),
    ),
  )

  assert_true(
    h.dispatch(
      "ms-swallow-trigger",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  guard h.id_by_tid.get("ms-swallow-menu") is Some(ms_menu) else {
    fail("expected ms-swallow-menu")
  }
  assert_true(
    h.handlers.contains(
      (ms_menu.value, @ui_protocol.EventKind::Click.to_byte()),
    ),
  )

  assert_true(
    h.dispatch(
      "cas-swallow-trigger",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  guard h.id_by_tid.get("cas-swallow-menu") is Some(cas_menu) else {
    fail("expected cas-swallow-menu")
  }
  assert_true(
    h.handlers.contains(
      (cas_menu.value, @ui_protocol.EventKind::Click.to_byte()),
    ),
  )

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: Naive UI upload supports Button trigger, manual submit, download, remove, and Dragger mode" {
  let h = FwHarness::install()
  let files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="doc1",
        name="spec.pdf",
        size_bytes=51200L,
        status=@ui_widgets.UploadFileStatus::Pending,
        path="/tmp/spec.pdf",
      ),
    ],
  )
  let drag_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([],
  )
  let picked = Ref(0)
  let submitted = Ref(0)
  let downloaded = Ref("")
  let removed = Ref("")
  let drag_picked = Ref(0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.upload(
        files,
        trigger_mode=@ui_widgets.UploadTriggerMode::Button("选择文件"),
        default_upload=false,
        submit_label="开始上传",
        show_download_button=true,
        show_remove_button=true,
        test_id="nu-btn",
        on_pick=fn() { picked.val = picked.val + 1 },
        on_submit=fn() { submitted.val = submitted.val + 1 },
        on_download=fn(it) { downloaded.val = it.path },
        on_remove=fn(id) { removed.val = id },
      ),
      @ui_widgets.upload(
        drag_files,
        trigger_mode=@ui_widgets.UploadTriggerMode::Dragger,
        max_files=3,
        test_id="nu-drag",
        on_pick=fn() { drag_picked.val = drag_picked.val + 1 },
      ),
    ])
  })

  // Button trigger invokes on_pick
  assert_true(
    h.dispatch(
      "nu-btn-trigger",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(picked.val, 1)

  // Manual submit invokes on_submit when Pending files exist
  assert_true(
    h.dispatch("nu-btn-submit", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(submitted.val, 1)

  // Download button passes full UploadFileItem (including path)
  assert_true(
    h.dispatch(
      "nu-btn-download-doc1",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(downloaded.val, "/tmp/spec.pdf")

  // Remove button removes from list & fires on_remove
  assert_true(
    h.dispatch(
      "nu-btn-remove-doc1",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(removed.val, "doc1")
  assert_eq(files.peek().length(), 0)

  // Dragger mode invokes on_pick
  assert_true(
    h.dispatch("nu-drag-area", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(drag_picked.val, 1)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: upload dragger keeps bg constant on hover, animates dashed border, and handles FileDrop" {
  let h = FwHarness::install()
  let drag_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([],
  )
  let btn_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([],
  )
  let dropped_drag : Ref[Array[String]] = Ref([])
  let dropped_btn : Ref[Array[String]] = Ref([])

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.upload(
        drag_files,
        trigger_mode=@ui_widgets.UploadTriggerMode::Dragger,
        max_files=2,
        test_id="drg",
        on_drop_paths=fn(ps) { dropped_drag.val = ps },
      ),
      @ui_widgets.upload(
        btn_files,
        trigger_mode=@ui_widgets.UploadTriggerMode::Button("上传"),
        test_id="ubtn",
        on_drop_paths=fn(ps) { dropped_btn.val = ps },
      ),
    ])
  })

  guard h.id_by_tid.get("drg-area") is Some(area_id) else {
    fail("expected drg-area")
  }
  guard h.id_by_tid.get("drg-border-active") is Some(border_id) else {
    fail("expected drg-border-active")
  }

  let idle_bg = h.bg_colors.get(area_id.value)
  assert_true(idle_bg is Some(_))
  assert_eq(h.opacities.get(border_id.value), Some((0.0 : Float)))

  // Hovering dragger animates active dashed border 0 -> 1 without changing bg_color
  assert_true(
    h.dispatch(
      "drg-area",
      @ui_protocol.EventKind::PointerEnter,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=40.0,
        y=40.0,
        local_x=40.0,
        local_y=40.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(h.bg_colors.get(area_id.value), idle_bg)
  assert_eq(h.opacities.get(border_id.value), Some((1.0 : Float)))

  // Leaving dragger restores active dashed border opacity back to 0
  assert_true(
    h.dispatch(
      "drg-area",
      @ui_protocol.EventKind::PointerLeave,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        x=0.0,
        y=0.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(h.bg_colors.get(area_id.value), idle_bg)
  assert_eq(h.opacities.get(border_id.value), Some((0.0 : Float)))

  // OS FileDrop on dragger delivers paths to on_drop_paths
  assert_true(
    h.dispatch(
      "drg-area",
      @ui_protocol.EventKind::FileDrop,
      @ui_protocol.EventFrame::FileDrop(
        paths=["C:\\docs\\design.png", "C:\\docs\\spec.pdf"],
        x=60.0,
        y=60.0,
      ),
    ),
  )
  assert_eq(dropped_drag.val, ["C:\\docs\\design.png", "C:\\docs\\spec.pdf"])

  // OS FileDrop on Button trigger also delivers paths
  assert_true(
    h.dispatch(
      "ubtn-trigger",
      @ui_protocol.EventKind::FileDrop,
      @ui_protocol.EventFrame::FileDrop(
        paths=["/tmp/avatar.webp"],
        x=20.0,
        y=20.0,
      ),
    ),
  )
  assert_eq(dropped_btn.val, ["/tmp/avatar.webp"])

  // Reaching max_files=2 gates subsequent FileDrop on dragger
  drag_files.set([
    @ui_widgets.UploadFileItem::new(id="1", name="a.png"),
    @ui_widgets.UploadFileItem::new(id="2", name="b.png"),
  ])
  dropped_drag.val = []
  assert_true(
    h.dispatch(
      "drg-area",
      @ui_protocol.EventKind::FileDrop,
      @ui_protocol.EventFrame::FileDrop(paths=["c.png"], x=60.0, y=60.0),
    ),
  )
  assert_eq(dropped_drag.val.length(), 0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: demo_image_rgba, image_preview_gallery, previewable_image, and image_group" {
  // Procedural RGBA generator returns exact w*h*4 bytes and distinct presets
  let img0 = @ui_widgets.demo_image_rgba(0, width=64, height=48)
  let img1 = @ui_widgets.demo_image_rgba(1, width=64, height=48)
  let img2 = @ui_widgets.demo_image_rgba(2, width=64, height=48)
  let img3 = @ui_widgets.demo_image_rgba(3, width=64, height=48)
  assert_eq(img0.length(), 64 * 48 * 4)
  assert_eq(img1.length(), 64 * 48 * 4)
  assert_eq(img2.length(), 64 * 48 * 4)
  assert_eq(img3.length(), 64 * 48 * 4)
  assert_true(img0 != img1)
  assert_true(img1 != img2)
  assert_true(img2 != img3)

  let h = FwHarness::install()
  let open = @ui_reactive.use_signal(false)
  let cur_idx = @ui_reactive.use_signal(0)
  let downloaded_gal : Ref[(Int32, String)] = Ref((-1, ""))
  let closed_gal = Ref(0)
  let downloaded_single = Ref("")
  let downloaded_grp : Ref[(Int32, String)] = Ref((-1, ""))

  let items : Array[@ui_widgets.ImagePreviewItem] = [
    @ui_widgets.ImagePreviewItem::new(
      title="Sunset",
      src_label="64x48",
      width=480.0,
      height=320.0,
      rgba=img0,
      img_w=64,
      img_h=48,
    ),
    @ui_widgets.ImagePreviewItem::new(
      title="Neon City",
      src_label="64x48",
      width=500.0,
      height=340.0,
      rgba=img1,
      img_w=64,
      img_h=48,
    ),
    @ui_widgets.ImagePreviewItem::new(
      title="Nordic Sea",
      src_label="64x48",
      width=520.0,
      height=360.0,
      rgba=img2,
      img_w=64,
      img_h=48,
    ),
  ]

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.image_preview_gallery(
        open,
        items,
        current_index=cur_idx,
        zoom_step=0.25,
        test_id="gal",
        on_download=fn(idx, it) { downloaded_gal.val = (idx, it.title) },
        on_close=fn() { closed_gal.val = closed_gal.val + 1 },
      ),
      @ui_widgets.previewable_image(items[0], test_id="pimg", on_download=fn(
        it,
      ) {
        downloaded_single.val = it.title
      }),
      @ui_widgets.image_group(items, test_id="igrp", on_download=fn(idx, it) {
        downloaded_grp.val = (idx, it.title)
      }),
    ])
  })

  // Open multi-image gallery
  open.set(true)
  guard h.id_by_tid.get("gal-toolbar") is Some(tb_id) else {
    fail("expected gal-toolbar")
  }
  // Bottom pill toolbar MUST be horizontal Row
  assert_eq(h.directions.get(tb_id.value), Some(@ui_protocol.Direction::Row))

  guard h.id_by_tid.get("gal-stage") is Some(stage_id) else {
    fail("expected gal-stage")
  }
  guard h.id_by_tid.get("gal-counter") is Some(cnt_id) else {
    fail("expected gal-counter")
  }
  assert_eq(h.texts.get(cnt_id.value), Some("1 / 3"))

  // Rotate left (-90°), then rotate right (+90° -> 0°), then rotate right (+90°)
  assert_true(
    h.dispatch(
      "gal-rotate-left",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  guard h.transforms.get(stage_id.value) is Some(tr_l) else {
    fail("expected rotate-left transform")
  }
  assert_true(tr_l.rotation < (-1.5 : Float) && tr_l.rotation > (-1.6 : Float))

  assert_true(
    h.dispatch(
      "gal-rotate-right",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  guard h.transforms.get(stage_id.value) is Some(tr_0) else {
    fail("expected rotate-right transform")
  }
  assert_eq(tr_0.rotation, (0.0 : Float))

  // Zoom in via button (+25% -> 125%) & via wheel scroll up (+25% -> 150%) & zoom out (-25% -> 125%)
  assert_true(
    h.dispatch("gal-zoom-in", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(
    h.dispatch(
      "gal-stage",
      @ui_protocol.EventKind::Scroll,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=-120.0,
        scroll_x=0.0,
        scroll_y=0.0,
      ),
    ),
  )
  assert_true(
    h.dispatch("gal-zoom-out", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  guard h.transforms.get(stage_id.value) is Some(tr_z) else {
    fail("expected zoom transform")
  }
  assert_eq(tr_z.sx, (1.25 : Float))

  // Drag-to-pan moves tx / ty cleanly
  assert_true(
    h.dispatch(
      "gal-stage",
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=100.0,
        y=100.0,
        local_x=50.0,
        local_y=50.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    h.dispatch(
      "gal-stage",
      @ui_protocol.EventKind::PointerMove,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=145.0,
        y=80.0,
        local_x=95.0,
        local_y=30.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    h.dispatch(
      "gal-stage",
      @ui_protocol.EventKind::PointerUp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=145.0,
        y=80.0,
        local_x=95.0,
        local_y=30.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  guard h.transforms.get(stage_id.value) is Some(tr_pan) else {
    fail("expected pan transform")
  }
  assert_eq(tr_pan.tx, (45.0 : Float))
  assert_eq(tr_pan.ty, (-20.0 : Float))

  // 1:1 Reset restores scale=1.0, rotation=0.0, pan=(0,0)
  assert_true(
    h.dispatch("gal-reset", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  guard h.transforms.get(stage_id.value) is Some(tr_rst) else {
    fail("expected reset transform")
  }
  assert_eq(tr_rst.sx, (1.0 : Float))
  assert_eq(tr_rst.tx, (0.0 : Float))
  assert_eq(tr_rst.ty, (0.0 : Float))
  assert_eq(tr_rst.rotation, (0.0 : Float))

  // Next button switches 0 -> 1 and resets any active zoom; Prev wraps 0 -> 2
  assert_true(
    h.dispatch("gal-zoom-in", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(
    h.dispatch("gal-next", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(cur_idx.peek(), 1)
  assert_eq(h.texts.get(cnt_id.value), Some("2 / 3"))
  guard h.transforms.get(stage_id.value) is Some(tr_sw) else {
    fail("expected switch reset transform")
  }
  assert_eq(tr_sw.sx, (1.0 : Float))

  // Download passes active index & ImagePreviewItem
  assert_true(
    h.dispatch("gal-download", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(downloaded_gal.val, (1, "Neon City"))

  // Prev twice wraps 1 -> 0 -> 2
  assert_true(
    h.dispatch("gal-prev", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(cur_idx.peek(), 0)
  assert_true(
    h.dispatch("gal-prev", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(cur_idx.peek(), 2)
  assert_eq(h.texts.get(cnt_id.value), Some("3 / 3"))

  // Close button closes gallery & fires on_close
  assert_true(
    h.dispatch("gal-close", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_eq(open.peek(), false)
  assert_eq(closed_gal.val, 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // previewable_image click opens single lightbox & download works
  assert_true(
    h.dispatch("pimg", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  assert_true(h.id_by_tid.get("pimg-preview-stage") is Some(_))
  assert_true(
    h.dispatch(
      "pimg-preview-download",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(downloaded_single.val, "Sunset")
  assert_true(
    h.dispatch(
      "pimg-preview-close",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // image_group clicking thumbnail 2 opens gallery at index 2 (3 / 3)
  assert_true(
    h.dispatch("igrp-thumb-2", @ui_protocol.EventKind::Click, fw_click_event()),
  )
  guard h.id_by_tid.get("igrp-preview-counter") is Some(gcnt_id) else {
    fail("expected igrp-preview-counter")
  }
  assert_eq(h.texts.get(gcnt_id.value), Some("3 / 3"))
  assert_true(
    h.dispatch(
      "igrp-preview-download",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(downloaded_grp.val, (2, "Nordic Sea"))
  assert_true(
    h.dispatch(
      "igrp-preview-close",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "form_widgets: textarea vertical scroll_container, caret-follow scroll, and edge drag-selection" {
  let h = FwHarness::install()
  let scroll_calls : Array[(UInt32, Float)] = []
  let cur_y : Ref[Float] = Ref(0.0)
  @ui_protocol.set_scroll_to_hook(
    Some(fn(nid, _x, y, _smooth) {
      cur_y.val = y
      scroll_calls.push((nid.value, y))
      if h.handlers.get((nid.value, @ui_protocol.EventKind::Scroll.to_byte()))
        is Some(hid) {
        let _ = @ui_protocol.dispatch_event(
          hid,
          @ui_protocol.EventFrame::Scroll(
            dx=0.0,
            dy=0.0,
            scroll_x=0.0,
            scroll_y=y,
          ),
        )
      }
    }),
  )

  let initial_text = "Line 0\nLine 1\nLine 2\nLine 3\nLine 4\nLine 5\nLine 6\nLine 7\nLine 8\nLine 9"
  let val = @ui_reactive.use_signal(initial_text)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.textarea(
      val,
      autosize=false,
      min_rows=3,
      max_rows=3,
      font_size=14.0,
      test_id="ta-scr",
    )
  })

  // Inner viewport must be a real NodeKind::Scroll container
  guard h.id_by_tid.get("ta-scr-scroll") is Some(scroll_id) else {
    fail("expected ta-scr-scroll node")
  }
  assert_eq(
    h.node_kinds.get(scroll_id.value),
    Some(@ui_protocol.NodeKind::Scroll),
  )

  // Click near line 0 (top of viewport), then ArrowDown 6 times -> caret-follow scrolls down
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=16.0,
        y=14.0,
        local_x=16.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerUp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=16.0,
        y=14.0,
        local_x=16.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  for _ in 0..<6 {
    assert_true(
      h.dispatch(
        "ta-scr",
        @ui_protocol.EventKind::KeyDown,
        fw_key_event(@ui_protocol.KEY_DOWN),
      ),
    )
  }
  assert_true(scroll_calls.length() > 0)
  assert_true(cur_y.val > (40.0 : Float))

  // ArrowUp 6 times back to line 0 -> caret-follow scrolls back up to 0.0
  for _ in 0..<6 {
    assert_true(
      h.dispatch(
        "ta-scr",
        @ui_protocol.EventKind::KeyDown,
        fw_key_event(@ui_protocol.KEY_UP),
      ),
    )
  }
  assert_eq(cur_y.val, (0.0 : Float))

  // Edge drag-selection: press near line 0, drag below bottom edge (vp_h ~ 77px)
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=16.0,
        y=14.0,
        local_x=16.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerMove,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=32.0,
        y=120.0,
        local_x=32.0,
        local_y=120.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let after_move_y = cur_y.val
  assert_true(after_move_y > (0.0 : Float))
  assert_true(@ui_protocol.has_active_frame_timers())
  let (_, sel_lo1, sel_hi1) = h.last_selection.val
  assert_true(sel_hi1 > sel_lo1)

  // Holding pointer below bottom edge keeps auto-scrolling and expanding selection on frame steps
  for _ in 0..<6 {
    let _ = @ui_dsl.dispatch_frame_step_listeners(32.0)
  }
  assert_true(cur_y.val > after_move_y)
  let (_, sel_lo2, sel_hi2) = h.last_selection.val
  assert_true(sel_hi2 > sel_hi1)
  assert_eq(sel_lo2, sel_lo1)

  // Dragging above top edge auto-scrolls back up
  let peak_y = cur_y.val
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerMove,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=16.0,
        y=-20.0,
        local_x=16.0,
        local_y=-20.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  for _ in 0..<4 {
    let _ = @ui_dsl.dispatch_frame_step_listeners(32.0)
  }
  assert_true(cur_y.val < peak_y)

  // Releasing pointer stops the frame timer immediately
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerUp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=16.0,
        y=-20.0,
        local_x=16.0,
        local_y=-20.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(@ui_protocol.has_active_frame_timers(), false)

  // Sync from mouse wheel EventFrame::Scroll keeps hit-testing aligned to scrolled lines
  assert_true(
    h.dispatch(
      "ta-scr-scroll",
      @ui_protocol.EventKind::Scroll,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=80.0,
        scroll_x=0.0,
        scroll_y=100.0,
      ),
    ),
  )
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=16.0,
        y=14.0,
        local_x=16.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let (scrolled_caret, _, _) = h.last_selection.val
  assert_true(scrolled_caret > 20)
  assert_true(
    h.dispatch(
      "ta-scr",
      @ui_protocol.EventKind::PointerUp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=16.0,
        y=14.0,
        local_x=16.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )

  @ui_protocol.set_scroll_to_hook(None)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}

///|
test "Naive UI parity: hex_color_picker modes/trigger, cascader multiple/tags, upload ImageCard+limits" {
  let h = FwHarness::install()
  let col = @ui_reactive.use_signal("#18A058")
  let cas_single : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let cas_multi : @ui_reactive.Signal[Array[Array[String]]] = @ui_reactive.use_signal([],
  )
  let cas_opts : Array[@ui_widgets.CascaderOption] = [
    @ui_widgets.CascaderOption::new(value="a", label="Alpha", children=[
      @ui_widgets.CascaderOption::new(value="a1", label="A1"),
      @ui_widgets.CascaderOption::new(value="a2", label="A2"),
    ]),
  ]
  let up_files = @ui_reactive.use_signal([
    @ui_widgets.UploadFileItem::new(
      id="img-1",
      name="photo.png",
      size_bytes=120000L,
      status=@ui_widgets.UploadFileStatus::Done,
    ),
  ])
  let custom_called = Ref(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.hex_color_picker(
        col,
        modes=[
          @ui_widgets.ColorPickerMode::Hex,
          @ui_widgets.ColorPickerMode::Rgb,
          @ui_widgets.ColorPickerMode::Hsl,
        ],
        show_preview=true,
        actions=[
          @ui_widgets.ColorPickerAction::Clear,
          @ui_widgets.ColorPickerAction::Confirm,
        ],
        render_trigger=fn(_c, _open) {
          @ui_dsl.text("Custom trigger", test_id="cp-custom-trig")
        },
        test_id="cp-par",
      ),
      @ui_widgets.cascader(
        cas_single,
        cas_opts,
        multiple=true,
        selected_paths=cas_multi,
        max_tag_count=1,
        action=fn() { @ui_dsl.text("Footer", test_id="cas-par-footer") },
        test_id="cas-par",
      ),
      @ui_widgets.upload(
        up_files,
        list_type=@ui_widgets.UploadListType::ImageCard,
        max_files=3,
        max_file_size_bytes=1024,
        custom_request=fn(_item, _on_p, on_ok, _on_err) {
          custom_called.val = true
          on_ok()
        },
        test_id="up-par",
      ),
    ])
  })

  // 1) ColorPicker custom trigger mounted
  assert_true(h.id_by_tid.get("cp-custom-trig") is Some(_))

  // 2) Cascader multiple mode opens with action footer & checkbox selects full branch
  assert_true(
    h.dispatch(
      "cas-par-trigger",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_true(h.id_by_tid.get("cas-par-footer") is Some(_))
  assert_true(
    h.dispatch(
      "cas-par-check-a",
      @ui_protocol.EventKind::Click,
      fw_click_event(),
    ),
  )
  assert_eq(cas_multi.peek().length(), 2)

  // 3) Upload ImageCard renders inline "+" trigger card alongside existing photo card
  assert_true(h.id_by_tid.get("up-par-trigger") is Some(_))
  assert_true(h.id_by_tid.get("up-par-card-img-1") is Some(_))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  FwHarness::cleanup()
}
