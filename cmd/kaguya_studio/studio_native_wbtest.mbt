///|
test "parse_studio_cli handles route, theme, lang, splash, and renderer flags" {
  let cli = parse_studio_cli([
    "kaguya_studio", "--route", "/labs/mcp-todo", "--theme", "light", "--lang", "en",
    "--skip-splash", "--width", "1440", "--height", "900", "--cpu", "--ui-tools",
    "full",
  ])
  assert_eq(
    route_from_cli(cli.route_arg),
    @studio_core.StudioRoute::Lab("mcp-todo"),
  )
  assert_eq(theme_pref_from_cli(cli.theme_arg), @ui_dsl.ThemePreference::Light)
  assert_eq(cli.lang_arg, "en-US")
  assert_true(cli.skip_splash)
  assert_eq(cli.width, 1440)
  assert_eq(cli.height, 900)
}
