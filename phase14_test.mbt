///|
#derive(Eq, ToJson, @json.FromJson)
priv enum Phase14Route {
  Dashboard
  Doc(id~ : Int32)
  Settings
}

///|
fn setup_phase14_headless(
  width~ : Int32 = 480,
  height~ : Int32 = 320,
) -> @engine_core.HeadlessApp {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let app = @engine_core.HeadlessApp::new(width~, height~)
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  app
}

///|
test "Phase 14 E2E: ui_store + ui_net + ui_query + resource_boundary + HeadlessApp pending_tasks" {
  let app = setup_phase14_headless()
  let mock_net = @ui_net.MockNetTransport::new(defer_responses=true)
  mock_net.stub_ok("https://api.kaguya.dev/doc/1", "Kaguya Phase 14 Ready")
  mock_net.install()
  let mock_store = @ui_storage.MockStorageBackend::new()
  mock_store.install()

  let user_store_def = @ui_store.define_store("p14_session", fn() {
    @ui_storage.use_persisted_state("p14_user", "guest")
  })

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let user_sig = user_store_def.use_store()
    let _ = @ui_dsl.column(children=[
      @ui_dsl.text_dyn(fn() { "User: \{user_sig.get()}" }, test_id="p14-user"),
      @ui_dsl.resource_boundary(
        loading=fn() { @ui_dsl.text("Fetching doc...", test_id="p14-loading") },
        error=fn(msg, retry) {
          @ui_widgets.button(
            "Retry: \{msg}",
            test_id="p14-retry",
            on_click=retry,
          )
        },
        fn() {
          let q = @ui_query.use_query(
            key=fn() { "https://api.kaguya.dev/doc/1" },
            fetcher=fn(url, done) {
              let _ = @ui_net.fetch(@ui_net.HttpRequest::get(url), on_complete=fn(
                res,
              ) {
                match res {
                  Ok(resp) => done(Ok(resp.text()))
                  Err(_) => done(Err("fetch failed"))
                }
              })
            },
          )
          @ui_dsl.text_dyn(
            fn() { q.data.get().unwrap_or("") },
            test_id="p14-doc-body",
          )
        },
      ),
    ])
  })
  app.advance(ms=16.0)
  // Both ui_query and ui_net report pending tasks while deferred -> HeadlessApp::pending_tasks > 0
  assert_true(app.pending_tasks() > 0)
  assert_true(app.arena().node_id_by_test_id("p14-loading") is Some(_))

  // Update persisted store via store_action
  let _ = @ui_store.store_action("p14_session", "login", fn() {
    user_store_def.use_store().set("wyate")
  })
  assert_eq(@ui_storage.pref_get("p14_user"), Some("\"wyate\""))

  // Flush deferred network response -> pending_tasks drops to 0, boundary swaps to Ready
  let _ = mock_net.flush_pending()
  app.advance(ms=16.0)
  assert_eq(app.pending_tasks(), 0)
  assert_true(app.arena().node_id_by_test_id("p14-loading") is None)
  assert_true(app.arena().node_id_by_test_id("p14-doc-body") is Some(_))

  scope.dispose()
  user_store_def.reset()
  @ui_net.clear_net_transport()
  @ui_storage.clear_storage_backend()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 14 E2E: ui_router StackOutlet, NestedOutlet, and WorkspaceTabRouter Keep-Alive scroll preservation" {
  let app = setup_phase14_headless(width=480, height=240)
  let router = @ui_router.Router::new(Phase14Route::Dashboard)
  let sidebar_mounts = Ref(0)
  let ws : @ui_router.TabWorkspace[Phase14Route] = @ui_router.TabWorkspace::new(
    initial_tabs=[Phase14Route::Doc(id=1)],
    max_kept_alive=4,
  )

  let (_, scope) = @ui_reactive.with_scope(fn() {
    sidebar_mounts.val = sidebar_mounts.val + 1
    let _ = @ui_dsl.column(children=[
      @ui_router.nested_outlet(
        router,
        match_branch=fn(r) {
          match r {
            Settings => Some("settings")
            _ => None
          }
        },
        render=fn(_) { @ui_dsl.text("Settings Panel", test_id="p14-settings") },
        fallback=fn() {
          @ui_router.workspace_tab_outlet(
            ws,
            key=fn(r) {
              match r {
                Doc(id~) => id
                _ => 0
              }
            },
            render=fn(r) {
              match r {
                Doc(id~) => {
                  let rows : Array[@ui_dsl.Node] = []
                  for i in 0..<15 {
                    rows.push(@ui_dsl.text("Doc \{id} line \{i}", size=16.0))
                  }
                  @ui_dsl.scroll_container(
                    width=@ui_protocol.Size::Px(320.0),
                    height=@ui_protocol.Size::Px(100.0),
                    test_id="p14-doc-scroll-\{id}",
                    children=rows,
                  )
                }
                _ => @ui_dsl.text("Other")
              }
            },
          )
        },
      ),
    ])
  })
  app.advance(ms=16.0)
  assert_eq(sidebar_mounts.val, 1)
  let scroll1 = app.arena().node_id_by_test_id("p14-doc-scroll-1").unwrap()
  let _ = app.arena().set_scroll_offset(scroll1, 0.0, 88.0)

  // Open second tab -> first tab goes Keep-Alive (DisplayMode::None)
  let _ = ws.open_tab(Phase14Route::Doc(id=2))
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p14-doc-scroll-2") is Some(_))

  // Switch back to first tab -> scroll_y is 100% preserved!
  assert_eq(ws.activate_tab(0), true)
  app.advance(ms=16.0)
  assert_eq(app.arena().scroll_offset(scroll1), ((0.0 : Float), (88.0 : Float)))

  // Navigate NestedOutlet to Settings -> sidebar never remounts
  assert_eq(router.push(Phase14Route::Settings), true)
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p14-settings") is Some(_))
  assert_eq(sidebar_mounts.val, 1)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
