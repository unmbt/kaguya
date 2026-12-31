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

///|
test "ui_i18n: CLDR-style t_plural resolves zero/one/other with locale-first fallback and params" {
  let i18n = @ui_i18n.I18nCatalog::new(locale="en", fallback_locale="en")
  i18n.add_messages(
    "en",
    Map([
      ("files.zero", "No {kind} files"),
      ("files.one", "{count} {kind} file"),
      ("files.other", "{count} {kind} files"),
      ("msgs.one", "{count} message"),
      ("msgs.other", "{count} messages"),
    ]),
  )
  i18n.add_messages("zh-CN", Map([("files.other", "{count} 个{kind}文件")]))

  let p = Map([("kind", "MoonBit")])
  assert_eq(i18n.t_plural("files", 0, params=p), "No MoonBit files")
  assert_eq(i18n.t_plural("files", 1, params=p), "1 MoonBit file")
  assert_eq(i18n.t_plural("files", 5, params=p), "5 MoonBit files")
  // Missing .zero falls back to .other in same locale
  assert_eq(i18n.t_plural("msgs", 0), "0 messages")
  assert_eq(i18n.t_plural("msgs", 1), "1 message")

  // In zh-CN, only .other is defined: count=0 and count=1 resolve to zh-CN .other (not English .zero/.one!)
  i18n.set_locale("zh-CN")
  assert_eq(i18n.t_plural("files", 0, params=p), "0 个MoonBit文件")
  assert_eq(i18n.t_plural("files", 1, params=p), "1 个MoonBit文件")
  assert_eq(i18n.t_plural("files", 3, params=p), "3 个MoonBit文件")
  // Completely missing key base in zh-CN falls back to fallback_locale ("en")
  assert_eq(i18n.t_plural("msgs", 1), "1 message")
}

///|
test "ui_i18n: format_number and locale-aware format_currency" {
  assert_eq(@ui_i18n.format_number(1234567.89), "1,234,567.89")
  assert_eq(@ui_i18n.format_number(1234.5, decimals=0), "1,235")
  assert_eq(
    @ui_i18n.format_number(
      1234.56,
      decimals=2,
      thousands_sep=".",
      decimal_sep=",",
    ),
    "1.234,56",
  )
  assert_eq(@ui_i18n.format_number(-42.5, decimals=2), "-42.50")
  assert_eq(@ui_i18n.format_number(0.05, decimals=2), "0.05")
  assert_eq(@ui_i18n.format_number(999.999, decimals=2), "1,000.00")
  assert_eq(@ui_i18n.format_number(-0.001, decimals=2), "0.00")

  let i18n = @ui_i18n.I18nCatalog::new(locale="zh-CN")
  assert_eq(i18n.format_currency(1234.5), "¥1,234.50")
  assert_eq(i18n.format_currency(-99.9, currency="USD"), "-$99.90")

  i18n.set_locale("en-US")
  assert_eq(i18n.format_currency(1234.5, currency="USD"), "$1,234.50")

  i18n.set_locale("ja-JP")
  assert_eq(i18n.format_currency(1234.6, currency="JPY"), "¥1,235")

  i18n.set_locale("de-DE")
  assert_eq(i18n.format_currency(1234.5, currency="EUR"), "1.234,50 €")
  assert_eq(i18n.format_currency(-1234.5, currency="EUR"), "-1.234,50 €")
}

///|
test "ui_i18n: provide_i18n and use_i18n reactive context without prop drilling" {
  assert_true(@ui_i18n.use_i18n() is None)
  let catalog = @ui_i18n.I18nCatalog::new(locale="en")
  catalog.add_messages("en", Map([("title", "Workspace")]))
  catalog.add_messages("zh-CN", Map([("title", "工作区")]))

  let observed = Ref("")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_i18n.provide_i18n(catalog, fn() {
      let captured_ctx = @ui_reactive.capture_context_snapshot()
      let _ = @ui_reactive.use_effect(fn() {
        @ui_reactive.with_context_snapshot(captured_ctx, fn() {
          match @ui_i18n.use_i18n() {
            Some(c) => observed.val = c.t("title")
            None => observed.val = "missing"
          }
        })
      })
    })
  })
  assert_eq(observed.val, "Workspace")
  catalog.set_locale("zh-CN")
  assert_eq(observed.val, "工作区")
  assert_true(@ui_i18n.use_i18n() is None)
  scope.dispose()
}
