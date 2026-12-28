///|
test "button binds click event and cleans up handler on scope disposal" {
  @ui_protocol.reset_bridge()
  let bound_handlers : Array[@ui_protocol.HandlerId] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::BindEvent(handler_id~, ..) =>
        bound_handlers.push(handler_id)
      _ => ()
    }
  })

  let clicks : Ref[Int32] = Ref(0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.button(
      "+1",
      variant=@ui_widgets.ButtonVariant::Primary,
      on_click=fn() { clicks.val = clicks.val + 1 },
    )
  })
  assert_eq(bound_handlers.length(), 1)
  let hid = bound_handlers[0]
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=5.0,
    local_y=5.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(hid, click_evt))
  assert_eq(clicks.val, 1)

  scope.dispose()
  assert_true(!@ui_protocol.dispatch_event(hid, click_evt))
  @ui_protocol.clear_direct_sink()
}
