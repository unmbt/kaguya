///|
fn assert_recipe_clean_in_both_themes(
  name : String,
  mount : () -> @ui_dsl.Node,
) -> Unit raise {
  for tokens in [@ui_dsl.ThemeTokens::light(), @ui_dsl.ThemeTokens::dark()] {
    let bg = tokens.bg_canvas
    let app = @engine_core.HeadlessApp::new(width=1024, height=768)
    @ui_protocol.reset_bridge()
    @ui_dsl.reset_dsl_mounts()
    @ui_protocol.clear_batch_sink()
    @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
    let (_, scope) = @ui_reactive.with_scope(fn() {
      let theme_sig = @ui_reactive.use_signal(tokens)
      @ui_dsl.provide_theme(theme_sig, mount)
    })
    app.advance()
    let issues = app.audit_layout(default_bg=bg)
    if issues.length() > 0 {
      let first = issues[0]
      scope.dispose()
      @ui_protocol.clear_direct_sink()
      fail(
        "Recipe '\{name}' failed audit_layout (\{issues.length()} issue(s)): [\{first.kind.name()}] \{first.message} | hint: \{first.fix_hint}",
      )
    }
    scope.dispose()
    @ui_protocol.clear_direct_sink()
  }
}

///|
test "all 8 golden recipes pass audit_layout with 0 defects in both Light and Dark themes" {
  assert_recipe_clean_in_both_themes(
    "master_detail_settings", @recipes.master_detail_settings,
  )
  assert_recipe_clean_in_both_themes(
    "searchable_virtual_table", @recipes.searchable_virtual_table,
  )
  assert_recipe_clean_in_both_themes(
    "command_palette_panel", @recipes.command_palette_panel,
  )
  assert_recipe_clean_in_both_themes(
    "tabbed_workspace", @recipes.tabbed_workspace,
  )
  assert_recipe_clean_in_both_themes(
    "streaming_ai_chat_panel", @recipes.streaming_ai_chat_panel,
  )
  assert_recipe_clean_in_both_themes(
    "form_wizard_with_toast", @recipes.form_wizard_with_toast,
  )
  assert_recipe_clean_in_both_themes(
    "genui_dynamic_card", @recipes.genui_dynamic_card,
  )
  let srv = @ui_mcp.Server::new(name="recipe-app", version="0.1.0")
  assert_recipe_clean_in_both_themes("agent_governance_view", fn() {
    @recipes.agent_governance_view(srv)
  })
}

///|
test "upgraded recipes support interactive section switching, command palette, and form wizard" {
  let app1 = @engine_core.HeadlessApp::new(width=1024, height=768)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { app1.apply_command(cmd) })
  let (_, scope1) = @ui_reactive.with_scope(fn() {
    let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
    @ui_dsl.provide_theme(theme_sig, @recipes.master_detail_settings)
  })
  app1.advance()
  assert_true(app1.query_rect("settings-pane-General") is Some(_))
  app1.click_by_id("settings-nav-Security")
  let _ = app1.settle(max_frames=20, step_ms=16.0)
  assert_true(app1.query_rect("settings-pane-Security") is Some(_))
  assert_true(app1.query_rect("settings-timeout-slider") is Some(_))
  scope1.dispose()

  let app2 = @engine_core.HeadlessApp::new(width=1024, height=768)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_direct_sink(fn(cmd) { app2.apply_command(cmd) })
  let (_, scope2) = @ui_reactive.with_scope(fn() {
    let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
    @ui_dsl.provide_theme(theme_sig, @recipes.command_palette_panel)
  })
  app2.advance()
  app2.click_by_id("cmd-palette-open-btn")
  let _ = app2.settle(max_frames=20, step_ms=16.0)
  assert_true(app2.query_rect("cmd-palette-overlay-search") is Some(_))
  scope2.dispose()

  let app3 = @engine_core.HeadlessApp::new(width=1024, height=768)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_direct_sink(fn(cmd) { app3.apply_command(cmd) })
  let (_, scope3) = @ui_reactive.with_scope(fn() {
    let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
    @ui_dsl.provide_theme(theme_sig, @recipes.form_wizard_with_toast)
  })
  app3.advance()
  assert_true(app3.query_rect("wizard-steps") is Some(_))
  assert_true(app3.query_rect("wizard-project-input") is Some(_))
  app3.click_by_id("wizard-next")
  let _ = app3.settle(max_frames=20, step_ms=16.0)
  assert_true(app3.query_rect("wizard-target-radio") is Some(_))
  app3.click_by_id("wizard-next")
  let _ = app3.settle(max_frames=20, step_ms=16.0)
  assert_true(app3.query_rect("wizard-toast-host") is Some(_))
  scope3.dispose()
  @ui_protocol.clear_direct_sink()
}
