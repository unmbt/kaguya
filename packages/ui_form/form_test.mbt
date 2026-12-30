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
  scope.dispose()
}
