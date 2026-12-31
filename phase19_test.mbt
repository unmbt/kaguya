///|
#derive(Eq, ToJson, @json.FromJson)
priv enum Phase19Route {
  Overview
  Explorer(path~ : String)
  Settings
}

///|
priv struct Phase19WorkspaceStore {
  sidebar_tab : @ui_reactive.Signal[String]
  token : @ui_reactive.Signal[String]
  zoom : @ui_reactive.Signal[Int32]
}

///|
fn setup_phase19_headless(
  width~ : Int32 = 960,
  height~ : Int32 = 640,
) -> @engine_core.HeadlessApp {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let app = @engine_core.HeadlessApp::new(width~, height~)
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  app
}

///|
test "Phase 19 E2E: ui_store + ui_store_persist + ui_router deferred exit + 18 desktop widgets in HeadlessApp" {
  let app = setup_phase19_headless()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  // 1. Setup MockStorageBackend + dual persistence (Prefs + Keychain) + time-travel plugin
  let mock_storage = @ui_storage.MockStorageBackend::new()
  mock_storage.install()
  let (tt_plugin, tt) = @ui_store.time_travel_plugin(max_snapshots=16)
  let ws_store_def = @ui_store.define_store(
    "p19_workspace",
    plugins=[
      @ui_store_persist.preferences_persist_plugin(
        options=@ui_store_persist.PersistOptions::default(paths=[
          "sidebar_tab", "zoom",
        ]),
      ),
      @ui_store_persist.secure_persist_plugin(
        service="kaguya.p19",
        options=@ui_store_persist.PersistOptions::default(paths=["token"]),
      ),
      tt_plugin,
    ],
    fn() {
      let sidebar_tab = @ui_store.use_store_field("sidebar_tab", "overview")
      let token = @ui_store.use_store_field("token", "")
      let zoom = @ui_store.use_store_field("zoom", 100)
      { sidebar_tab, token, zoom, }
    },
  )
  let st = ws_store_def.use_store()
  st.zoom.set(120)
  st.token.set("tok-secret-p19")
  assert_true(
    mock_storage.prefs.get("store:p19_workspace").unwrap().contains("120"),
  )
  assert_eq(
    mock_storage.prefs
    .get("store:p19_workspace")
    .unwrap()
    .contains("tok-secret-p19"),
    false,
  )
  assert_true(
    mock_storage.secrets
    .get("kaguya.p19::store:p19_workspace")
    .unwrap()
    .contains("tok-secret-p19"),
  )
  assert_eq(tt.undo(), true)
  assert_eq(st.token.peek(), "")
  assert_eq(tt.redo(), true)
  assert_eq(st.token.peek(), "tok-secret-p19")

  // 2. Setup Router with URL codec, async guard, and TabWorkspace
  let router_ctx : @ui_router.RouterContext[Phase19Route] = @ui_router.create_router_context()
  let codec : @ui_router.RouteCodec[Phase19Route] = {
    encode: fn(r) {
      match r {
        Overview => "kaguya://overview"
        Explorer(path~) => "kaguya://explorer/\{path}"
        Settings => "kaguya://settings"
      }
    },
    decode: fn(raw) {
      let parsed = @ui_router.ParsedUrl::parse(raw)
      match
        @ui_router.match_route_pattern(
          "/explorer/*filepath",
          parsed.full_segments(),
        ) {
        Some(params) =>
          Some(
            Phase19Route::Explorer(path=params.get("filepath").unwrap_or("")),
          )
        None =>
          if parsed.host == "settings" {
            Some(Phase19Route::Settings)
          } else {
            Some(Phase19Route::Overview)
          }
      }
    },
  }
  let router = @ui_router.Router::new(
    Phase19Route::Overview,
    codec~,
    store_key="p19_e2e_router",
  )
  let ws_tabs : @ui_router.TabWorkspace[Phase19Route] = @ui_router.TabWorkspace::new(
    initial_tabs=[Phase19Route::Overview],
    max_kept_alive=4,
    store_key="p19_e2e_tabs",
  )
  assert_eq(ws_tabs.pin_tab(0), true)
  let _ = ws_tabs.open_tab(Phase19Route::Explorer(path="src/main.mbt"))
  assert_eq(ws_tabs.tabs.peek().length(), 2)

  // 3. Mount full desktop shell with new Phase 19 widgets + stack_outlet with deferred exit
  let collapsed = @ui_reactive.use_signal(false)
  let step = @ui_reactive.use_signal(1)
  let alert_open = @ui_reactive.use_signal(true)
  let dropped_files : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let color_sig = @ui_reactive.use_signal(@ui_protocol.Color::hex(0x2080F0U))
  let pin_sig = @ui_reactive.use_signal("1234")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_router.provide_router(router_ctx, router, fn() {
      let _ = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        test_id="p19-app-root",
        children=[
          @ui_widgets.toolbar(
            left=[
              @ui_router.router_link(
                router,
                to=Phase19Route::Overview,
                label="Overview",
                test_id="p19-link-overview",
              ),
              @ui_router.router_link(
                router,
                to=Phase19Route::Settings,
                label="Settings",
                test_id="p19-link-settings",
              ),
            ],
            right=[
              @ui_widgets.kbd(["Ctrl", "K"]),
              @ui_widgets.avatar(
                "Kaguya Bot",
                status=@ui_widgets.AvatarStatus::Online,
                test_id="p19-avatar",
              ),
            ],
            test_id="p19-toolbar",
          ),
          @ui_dsl.row(flex_grow=1.0, children=[
            @ui_widgets.sidebar(
              st.sidebar_tab,
              [
                @ui_widgets.SidebarItem::new(
                  id="overview",
                  label="Overview",
                  icon="O",
                  section="WORKSPACE",
                ),
                @ui_widgets.SidebarItem::new(
                  id="files",
                  label="Explorer",
                  icon="F",
                  section="WORKSPACE",
                ),
              ],
              collapsed~,
              test_id="p19-sidebar",
            ),
            @ui_dsl.column(flex_grow=1.0, gap=8.0, children=[
              @ui_widgets.alert(
                "Phase 19 Active",
                closable=true,
                visible=alert_open,
                test_id="p19-alert",
              ),
              @ui_router.stack_outlet(
                router,
                exit_transition=@ui_widgets.motion_fade_in_scale_up(),
                enter_transition=@ui_widgets.motion_fade_down(),
                render=fn(r) {
                  match r {
                    Overview =>
                      @ui_dsl.column(gap=8.0, test_id="p19-route-overview", children=[
                        @ui_widgets.stat_card(
                          "Zoom",
                          fn() { "\{st.zoom.get()}%" },
                          trend="+20%",
                          test_id="p19-stat",
                        ),
                        @ui_widgets.steps(
                          step,
                          [
                            @ui_widgets.StepItem::new(title="Store"),
                            @ui_widgets.StepItem::new(title="Router"),
                            @ui_widgets.StepItem::new(title="Widgets"),
                          ],
                          test_id="p19-steps",
                        ),
                        @ui_widgets.file_dropzone(
                          dropped_files,
                          accept_extensions=[".mbt"],
                          test_id="p19-dropzone",
                        ),
                        @ui_widgets.color_picker(color_sig, test_id="p19-color"),
                        @ui_widgets.pin_input(
                          pin_sig,
                          length=4,
                          test_id="p19-pin",
                        ),
                      ])
                    Explorer(path~) =>
                      @ui_widgets.descriptions(
                        [
                          @ui_widgets.DescriptionItem::new(
                            label="File",
                            value=path,
                          ),
                        ],
                        test_id="p19-route-explorer",
                      )
                    Settings =>
                      @ui_widgets.result_view(
                        @ui_widgets.ResultStatus::Success,
                        "Settings Ready",
                        test_id="p19-route-settings",
                      )
                  }
                },
              ),
            ]),
          ]),
          @ui_widgets.status_bar(
            left=[@ui_widgets.StatusBarItem::new(id="mode", text="Phase 19")],
            right=[@ui_widgets.StatusBarItem::new(id="fps", text="120Hz")],
            test_id="p19-statusbar",
          ),
        ],
      )
    })
  })

  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p19-route-overview") is Some(_))
  assert_true(app.arena().node_id_by_test_id("p19-alert") is Some(_))

  // Navigate via Deep Link URL -> triggers deferred exit on Overview route
  assert_eq(
    router.navigate_url("kaguya://explorer/packages/ui_store/store.mbt"),
    true,
  )
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_true(app.arena().node_id_by_test_id("p19-route-explorer") is Some(_))
  // Old route stays alive during 200ms exit transition, then cleanly unmounts
  assert_true(app.arena().node_id_by_test_id("p19-route-overview") is Some(_))
  let _ = @ui_dsl.tick_exiting_transitions(250.0)
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p19-route-overview") is None)

  // Dismiss alert -> Naive UI height-expand exit transition completes cleanly
  alert_open.set(false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let _ = @ui_dsl.tick_exiting_transitions(320.0)
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p19-alert") is None)

  // Zero untracked signal read diagnostics across the whole desktop shell!
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  ws_store_def.reset()
  @ui_reactive.set_diagnostics_enabled(false)
  @ui_storage.clear_storage_backend()
  @ui_protocol.clear_direct_sink()
}
