///|
/// Phase 15 End-to-End HeadlessApp Integration Tests:
/// - `ui_image`: embedded asset + remote URL loading + prescaling + LRU cache
/// - `ui_base`: `use_floating_anchor` reactive viewport collision positioning
/// - `ui_widgets`: desktop productivity widgets (`split_pane`, `toast_host`,
///   `command_palette`, `number_input`, `segmented_control`, `pagination`)
/// - `ui_form`: dirty detection, validation, auto-focus first invalid field, `A11Y_STATE_INVALID`
/// - `ui_i18n`: zero-remount `Signal[Locale]` text updates
/// - Drag & Drop (`on_file_drop` + `use_sortable_list`) & RGBA image clipboard

///|
test "phase15: ui_form auto-focuses first invalid field and sets A11Y_STATE_INVALID" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=640, height=400)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let ((form, email_node_id), scope) = @ui_reactive.with_detached_scope(fn() {
    let form = @ui_form.use_form()
    let email = form.field(
      "email",
      "",
      validator=@ui_form.compose_validators([
        @ui_form.required(),
        @ui_form.email_format(),
      ]),
    )
    let input = @ui_widgets.text_input(email.value, test_id="email-input")
    let _ = email.bind_node(input)
    let _ = @ui_dsl.column(children=[input])
    (form, input.id)
  })
  app.advance(ms=16.0)
  assert_true(!form.validate_all())
  app.advance(ms=16.0)
  assert_eq(app.arena().focused_node_id(), Some(email_node_id))
  let a11y_bits = match app.arena().semantics_of(email_node_id) {
    Some(p) =>
      match p.state_bits {
        Some(bits) => bits
        None => 0U
      }
    None => 0U
  }
  assert_true((a11y_bits & @ui_protocol.A11Y_STATE_INVALID) != 0U)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "phase15: ui_i18n updates leaf text in-place without remounting nodes" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=640, height=400)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let i18n = @ui_i18n.I18nCatalog::new(locale="en", fallback_locale="en")
  i18n.add_messages("en", Map([("title", "Welcome")]))
  i18n.add_messages("ja", Map([("title", "ようこそ")]))
  let (text_id, scope) = @ui_reactive.with_detached_scope(fn() {
    let label = i18n.t_node("title", test_id="i18n-title")
    let _ = @ui_dsl.column(children=[label])
    label.id
  })
  app.advance(ms=16.0)
  assert_eq(app.arena().node_text(text_id), Some("Welcome"))
  i18n.set_locale("ja")
  app.advance(ms=16.0)
  assert_eq(app.arena().node_id_by_test_id("i18n-title"), Some(text_id))
  assert_eq(app.arena().node_text(text_id), Some("ようこそ"))
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "phase15: FileDrop event, SortableList reorder, and RGBA clipboard roundtrip" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=640, height=400)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let dropped : Array[String] = []
  let items = @ui_reactive.use_signal(["A", "B", "C"])
  let ((drop_zone_id, sortable), scope) = @ui_reactive.with_detached_scope(fn() {
    let zone = @ui_dsl.column(test_id="drop-zone")
    @ui_dsl.on_file_drop(zone, fn(paths, _x, _y) {
      for p in paths {
        dropped.push(p)
      }
    })
    let s = @ui_dsl.use_sortable_list(items)
    (zone.id, s)
  })
  app.advance(ms=16.0)
  assert_true(
    app.drop_files(drop_zone_id, ["/tmp/a.png", "/tmp/b.md"], x=40.0, y=50.0),
  )
  assert_eq(dropped, ["/tmp/a.png", "/tmp/b.md"])

  sortable.begin_drag(2)
  sortable.hover(0)
  assert_true(sortable.drop())
  assert_eq(items.peek(), ["C", "A", "B"])

  let clip : @ui_protocol.ClipboardImage = {
    width: 2,
    height: 1,
    rgba: Bytes::make(8, b'\x80'),
  }
  @ui_protocol.clipboard_set_image(clip)
  assert_eq(@ui_protocol.clipboard_get_image(), Some(clip))

  let frame = @ui_protocol.EventFrame::FileDrop(
    paths=["doc.txt"],
    x=12.0,
    y=34.0,
  )
  let wire = @ui_protocol.encode_event(frame)
  let decoded = @ui_protocol.decode_event(wire)
  assert_eq(decoded, frame)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "phase15: ui_image + use_floating_anchor + desktop widgets mount cleanly" {
  @ui_protocol.reset_bridge()
  @ui_image.clear_embedded_assets()
  let app = @engine_core.HeadlessApp::new(width=800, height=600)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let sample = @ui_image.encode_krga(
    Bytes::make(16, b'\xFF'),
    width=2,
    height=2,
  )
  @ui_image.register_embedded_asset("icon.krga", sample)
  let (float_pos, scope) = @ui_reactive.with_detached_scope(fn() {
    let anchor = @ui_dsl.column(
      width=@ui_protocol.Size::Px(100.0),
      height=@ui_protocol.Size::Px(40.0),
      test_id="anchor-btn",
    )
    let pos = @ui_base.use_floating_anchor(
      anchor,
      floating_width=160.0,
      floating_height=80.0,
      viewport_width=800.0,
      viewport_height=600.0,
    )
    let ratio = @ui_reactive.use_signal((0.3 : Float))
    let count = @ui_reactive.use_signal(5.0)
    let seg = @ui_reactive.use_signal("day")
    let page = @ui_reactive.use_signal(1)
    let toasts = @ui_widgets.ToastStore::new()
    let _ = toasts.push("Ready", variant=@ui_widgets.ToastVariant::Success)
    let _ = @ui_dsl.column(children=[
      anchor,
      @ui_image.image(
        @ui_image.ImageSource::Asset("icon.krga"),
        width=@ui_protocol.Size::Px(32.0),
        height=@ui_protocol.Size::Px(32.0),
        test_id="hero-img",
      ),
      @ui_widgets.split_pane(ratio, fn() { @ui_dsl.text("Left") }, fn() {
        @ui_dsl.text("Right")
      }),
      @ui_widgets.number_input(count, min=0.0, max=10.0),
      @ui_widgets.segmented_control(seg, [("day", "Day"), ("week", "Week")]),
      @ui_widgets.pagination(page, 5),
      @ui_widgets.skeleton(),
      @ui_widgets.toast_host(toasts),
    ])
    pos
  })
  app.advance(ms=16.0)
  let pos = float_pos.get()
  assert_true(pos.y >= 40.0)
  scope.dispose()
  @ui_image.clear_embedded_assets()
  @ui_protocol.clear_direct_sink()
}
