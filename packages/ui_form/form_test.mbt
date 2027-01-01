///|
test "ui_form: dirty tracking, lens binding, validation, and reset" {
  let ((form, email, name), scope) = @ui_reactive.with_detached_scope(fn() {
    let form = @ui_form.use_form()
    let email = form.field(
      "email",
      "",
      validator=@ui_form.compose_validators([
        @ui_form.required(),
        @ui_form.email_format(),
      ]),
    )
    let name = form.field("name", "Ada", validator=@ui_form.min_length(2))
    (form, email, name)
  })
  assert_true(!form.is_dirty())
  assert_true(!form.validate_all())
  assert_true(email.error.peek() is Some(_))
  assert_true(name.error.peek() is None)

  email.value.set("ada@kaguya.dev")
  assert_true(form.is_dirty())
  let mut submitted = false
  assert_true(form.submit(fn() { submitted = true }))
  assert_true(submitted)
  assert_true(form.is_valid())

  form.reset_all()
  assert_true(!form.is_dirty())
  assert_eq(email.value.peek(), "")
  assert_eq(form.submitted_count.peek(), 0)
  assert_eq(email.touched.peek(), false)
  scope.dispose()
}

///|
test "ui_form: strict email_format rejects malformed addresses" {
  let check = @ui_form.email_format()
  // Valid emails
  assert_true(check("") is None)
  assert_true(check("ada@kaguya.dev") is None)
  assert_true(check("first.last+tag@sub.example.co.uk") is None)
  assert_true(check("user_99@my-host.io") is None)

  // Malformed emails that naive `@` + `.` check would miss
  assert_true(check("@.") is Some(_))
  assert_true(check("a@b.c") is Some(_)) // 1-char TLD
  assert_true(check("a..b@example.com") is Some(_)) // consecutive dots
  assert_true(check(".ada@example.com") is Some(_)) // leading dot
  assert_true(check("ada.@example.com") is Some(_)) // trailing dot
  assert_true(check("a@b@example.com") is Some(_)) // double @
  assert_true(check("ada @example.com") is Some(_)) // space inside
  assert_true(check("ada@-example.com") is Some(_)) // leading hyphen in domain
  assert_true(check("ada@example-.com") is Some(_)) // trailing hyphen in domain
  assert_true(check("ada@example.123") is Some(_)) // numeric TLD
  assert_true(check("ada@localhost") is Some(_)) // no dot / TLD
}

///|
test "ui_form: url_format, numeric_range, integer_only, alphanumeric, matches_field, custom_rule" {
  // url_format
  let url = @ui_form.url_format()
  assert_true(url("") is None)
  assert_true(url("https://kaguya.dev/docs?v=2#intro") is None)
  assert_true(url("http://localhost:8080/api") is None)
  assert_true(url("http://127.0.0.1:3000") is None)
  assert_true(url("HTTPS://SUB.DOMAIN.ORG/path") is None)
  assert_true(url("ftp://example.com") is Some(_))
  assert_true(url("https://") is Some(_))
  assert_true(url("https://bad host.com") is Some(_))
  assert_true(url("http://example.com:70000") is Some(_))
  assert_true(url("http://no-tld") is Some(_))
  assert_true(url("example.com") is Some(_))

  // numeric_range
  let age = @ui_form.numeric_range(min=0.0, max=120.5)
  assert_true(age("") is None)
  assert_true(age("0") is None)
  assert_true(age("42.75") is None)
  assert_true(age("120.5") is None)
  assert_true(age("-1") is Some(_))
  assert_true(age("120.6") is Some(_))
  assert_true(age("abc") is Some(_))
  assert_true(age("12.3.4") is Some(_))

  // integer_only
  let int_v = @ui_form.integer_only()
  assert_true(int_v("") is None)
  assert_true(int_v("0") is None)
  assert_true(int_v("-42") is None)
  assert_true(int_v("+100") is None)
  assert_true(int_v("3.14") is Some(_))
  assert_true(int_v("-") is Some(_))
  assert_true(int_v("12a") is Some(_))

  // alphanumeric
  let alnum = @ui_form.alphanumeric()
  assert_true(alnum("") is None)
  assert_true(alnum("Kaguya2026") is None)
  assert_true(alnum("kaguya_2026") is Some(_))
  assert_true(alnum("hello world") is Some(_))

  // matches_field + custom_rule
  let ((pw, confirm, even_num), scope) = @ui_reactive.with_detached_scope(fn() {
    let form = @ui_form.use_form()
    let pw = form.field(
      "password",
      "secret123",
      validator=@ui_form.min_length(6),
    )
    let confirm = form.field(
      "confirm",
      "",
      validator=@ui_form.matches_field(
        "password",
        pw.value,
        message="Passwords do not match",
      ),
    )
    let even_num = form.field(
      "even",
      3,
      validator=@ui_form.custom_rule(
        fn(n : Int32) { n % 2 == 0 },
        "Must be even",
      ),
    )
    (pw, confirm, even_num)
  })
  assert_true(!confirm.validate())
  assert_eq(confirm.error.peek(), Some("Passwords do not match"))
  confirm.value.set("secret123")
  assert_true(confirm.validate())
  assert_eq(confirm.error.peek(), None)
  pw.value.set("changed999")
  assert_true(!confirm.validate())

  assert_true(!even_num.validate())
  assert_eq(even_num.error.peek(), Some("Must be even"))
  even_num.value.set(4)
  assert_true(even_num.validate())
  assert_eq(even_num.error.peek(), None)
  scope.dispose()
}

///|
test "ui_form: validate_on_blur helper and FocusChange blur binding" {
  @ui_protocol.reset_bridge()
  let focus_handlers : Array[@ui_protocol.HandlerId] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::BindEvent(
        kind=@ui_protocol.EventKind::FocusChange,
        handler_id~,
        ..
      ) => focus_handlers.push(handler_id)
      _ => ()
    }
  })

  let ((form, user), scope) = @ui_reactive.with_detached_scope(fn() {
    let form = @ui_form.use_form()
    let user = form.field(
      "username",
      "",
      validator=@ui_form.compose_validators([
        @ui_form.required(),
        @ui_form.alphanumeric(),
      ]),
    )
    let box = @ui_dsl.row(children=[])
    let _ = user.bind_node(box, validate_on_blur=true)
    (form, user)
  })

  assert_eq(user.touched.peek(), false)
  assert_eq(user.error.peek(), None)
  assert_eq(focus_handlers.length(), 1)

  // Focus gain does NOT trigger blur validation
  assert_true(
    @ui_protocol.dispatch_event(
      focus_handlers[0],
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  assert_eq(user.touched.peek(), false)
  assert_eq(user.error.peek(), None)

  // Focus loss triggers validate_on_blur automatically
  assert_true(
    @ui_protocol.dispatch_event(
      focus_handlers[0],
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_eq(user.touched.peek(), true)
  assert_true(user.error.peek() is Some(_))

  // Valid value + direct validate_on_blur clears error
  user.value.set("ada42")
  assert_true(user.validate_on_blur())
  assert_eq(user.error.peek(), None)

  // reset_all restores initial state
  form.reset_all()
  assert_eq(user.value.peek(), "")
  assert_eq(user.touched.peek(), false)
  assert_eq(user.error.peek(), None)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 21C: visual form & form_item propagate FormControlContext, required marker, error feedback, and validating state" {
  @ui_protocol.reset_bridge()
  let tid_map : Map[String, @ui_protocol.NodeId] = Map([])
  let texts : Map[UInt32, String] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_map[test_id] = id
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      _ => ()
    }
  })

  let ctrl = @ui_form.use_form()
  let user = ctrl.field(
    "username",
    "",
    validator=@ui_form.required(message="Name required"),
  )
  let captured_ctx : Ref[@ui_dsl.FormControlContext?] = Ref(None)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_form.form(
      ctrl,
      size=@ui_dsl.ControlSize::Small,
      label_placement=@ui_form.FormLabelPlacement::Left,
      label_width=90.0,
      test_id="f21",
      children=fn() {
        [
          @ui_form.form_item(
            label="Username",
            field=user,
            required=true,
            test_id="fi-user",
            children=fn() {
              captured_ctx.val = @ui_dsl.use_form_control_context()
              @ui_dsl.column(test_id="fi-user-ctrl", children=[])
            },
          ),
        ]
      },
    )
  })
  match captured_ctx.val {
    Some(ctx) => {
      assert_eq(ctx.size, @ui_dsl.ControlSize::Small)
      assert_eq(ctx.disabled, false)
      assert_eq((ctx.status)(), @ui_dsl.FormStatus::Default)
    }
    None => fail("Expected FormControlContext to be provided inside form_item")
  }
  // Initially no error feedback node mounted
  assert_true(!tid_map.contains("fi-user-feedback"))
  // Submitting empty form triggers error feedback AND reactively updates context status!
  let ok = ctrl.submit(fn() { () })
  assert_eq(ok, false)
  assert_true(tid_map.contains("fi-user-feedback"))
  match captured_ctx.val {
    Some(ctx) => assert_eq((ctx.status)(), @ui_dsl.FormStatus::Error)
    None => fail("Missing FormControlContext")
  }
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
