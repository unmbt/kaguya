///|
test "ui_i18n: zero-remount translation, interpolation, fallback, and missing-key audit" {
  let i18n = @ui_i18n.I18nCatalog::new(locale="en", fallback_locale="en")
  i18n.add_messages(
    "en",
    Map([("greeting", "Hello, {name}!"), ("only_en", "Fallback text")]),
  )
  i18n.add_messages("zh-CN", Map([("greeting", "你好，{name}！")]))

  assert_eq(
    i18n.t("greeting", params=Map([("name", "Kaguya")])),
    "Hello, Kaguya!",
  )
  i18n.set_locale("zh-CN")
  assert_eq(
    i18n.t("greeting", params=Map([("name", "Kaguya")])),
    "你好，Kaguya！",
  )
  assert_eq(i18n.t("only_en"), "Fallback text")

  let missing = i18n.find_missing_keys()
  assert_eq(missing.length(), 1)
  assert_eq(missing[0], ("zh-CN", "only_en"))
}
