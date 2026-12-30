///|
#derive(Eq, Debug, ToJson, @json.FromJson)
priv enum TestRoute {
  Home
  Project(id~ : Int32)
  Settings(section~ : String)
  Login
}

///|
test "Phase 14C: ui_router ADT navigation, guards, Deep Link URL codec, and undoable MCP helper" {
  let authed = Ref(false)
  let codec : @ui_router.RouteCodec[TestRoute] = {
    encode: fn(r) {
      match r {
        Home => "app://home"
        Project(id~) => "app://project/\{id}"
        Settings(section~) => "app://settings/\{section}"
        Login => "app://login"
      }
    },
    decode: fn(url) {
      if url == "app://home" {
        Some(Home)
      } else if url == "app://settings/general" {
        Some(Settings(section="general"))
      } else if url == "app://project/42" {
        Some(Project(id=42))
      } else {
        None
      }
    },
  }
  let router = @ui_router.Router::new(TestRoute::Home, codec~)
  router.before_each(fn(_from, to) {
    if to is Settings(..) && !authed.val {
      @ui_router.GuardDecision::Redirect(TestRoute::Login)
    } else {
      @ui_router.GuardDecision::Allow
    }
  })

  assert_eq(router.current_peek(), TestRoute::Home)
  assert_eq(router.current_url(), "app://home")

  // Unauthenticated access to Settings redirects to Login
  assert_eq(router.navigate_url("app://settings/general"), true)
  assert_eq(router.current_peek(), TestRoute::Login)
  assert_eq(router.can_go_back(), true)

  // Authenticate and navigate via Deep Link
  authed.val = true
  assert_eq(router.navigate_url("app://project/42"), true)
  assert_eq(router.current_peek(), TestRoute::Project(id=42))
  assert_eq(router.back(), true)
  assert_eq(router.current_peek(), TestRoute::Login)
  assert_eq(router.forward(), true)
  assert_eq(router.current_peek(), TestRoute::Project(id=42))

  // Undoable navigation (for ui_mcp AgentActionJournal)
  let undo = router.navigate_undoable(TestRoute::Settings(section="general"))
  assert_true(undo is Some(_))
  assert_eq(router.current_peek(), TestRoute::Settings(section="general"))
  assert_true(router.describe_current_json().contains("app://settings/general"))
  undo.unwrap()()
  assert_eq(router.current_peek(), TestRoute::Project(id=42))
}

///|
test "Phase 14C: TabWorkspace Keep-Alive LRU eviction and tab lifecycle" {
  let ws : @ui_router.TabWorkspace[TestRoute] = @ui_router.TabWorkspace::new(
    initial_tabs=[TestRoute::Home],
    max_kept_alive=2,
  )
  assert_eq(ws.active_route(), Some(TestRoute::Home))
  let idx1 = ws.open_tab(TestRoute::Project(id=1))
  assert_eq(idx1, 1)
  assert_eq(ws.active_route(), Some(TestRoute::Project(id=1)))
  // Opening a 3rd tab exceeds max_kept_alive=2 -> evicts LRU tab (Home)
  let _ = ws.open_tab(TestRoute::Project(id=2))
  assert_eq(ws.tabs.peek().length(), 2)
  assert_eq(ws.active_route(), Some(TestRoute::Project(id=2)))
  assert_eq(ws.close_tab(1), true)
  assert_eq(ws.tabs.peek().length(), 1)
}
