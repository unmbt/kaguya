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

///|
test "Phase 19.2: ParsedUrl and match_route_pattern (:param and *wildcard)" {
  let u = @ui_router.ParsedUrl::parse(
    "myapp://project/42/files/src/main.mbt?tab=editor&search=hello%20world#line-10",
  )
  assert_eq(u.scheme, "myapp")
  assert_eq(u.host, "project")
  assert_eq(u.path, "/42/files/src/main.mbt")
  assert_eq(u.query_param("tab"), Some("editor"))
  assert_eq(u.query_param("search"), Some("hello world"))
  assert_eq(u.fragment, "line-10")

  let matched = @ui_router.match_route_pattern(
    "/project/:id/files/*filepath",
    u.full_segments(),
  )
  assert_true(matched is Some(_))
  let params = matched.unwrap()
  assert_eq(params.get("id"), Some("42"))
  assert_eq(params.get("filepath"), Some("src/main.mbt"))

  let direct = @ui_router.match_path(
    "/users/:uid/posts/:pid", "/users/7/posts/99",
  )
  assert_eq(direct.unwrap().get("uid"), Some("7"))
  assert_eq(direct.unwrap().get("pid"), Some("99"))
  assert_true(@ui_router.match_path("/users/:uid", "/posts/1") is None)
}

///|
test "Phase 19.2: back/forward Redirect bug fix, before_leave auto-cleanup, after_each, and max_history" {
  let router = @ui_router.Router::new(
    TestRoute::Home,
    store_key="p19_guards",
    max_history=3,
  )
  let transitions : Array[String] = []
  router.after_each(fn(_from, to) {
    match to {
      Home => transitions.push("home")
      Project(id~) => transitions.push("project:\{id}")
      Settings(section~) => transitions.push("settings:\{section}")
      Login => transitions.push("login")
    }
  })
  let require_login_on_settings = Ref(false)
  router.before_each(fn(_from, to) {
    if to is Settings(..) && require_login_on_settings.val {
      @ui_router.GuardDecision::Redirect(TestRoute::Login)
    } else {
      @ui_router.GuardDecision::Allow
    }
  })

  assert_eq(router.push(TestRoute::Settings(section="sec")), true)
  assert_eq(router.push(TestRoute::Project(id=1)), true)
  // Now enable guard: back() targets Settings -> Redirect(Login) MUST land on Login!
  require_login_on_settings.val = true
  assert_eq(router.back(), true)
  assert_eq(router.current_peek(), TestRoute::Login)

  // Component-scoped before_leave blocks navigation until scope disposes
  let dirty = Ref(true)
  let (_, form_scope) = @ui_reactive.with_scope(fn() {
    router.before_leave(fn(_from, _to) { !dirty.val })
  })
  assert_eq(router.push(TestRoute::Project(id=2)), false)
  assert_eq(router.current_peek(), TestRoute::Login)
  form_scope.dispose()
  assert_eq(router.push(TestRoute::Project(id=2)), true)
  assert_eq(router.current_peek(), TestRoute::Project(id=2))

  // max_history=3 trims oldest entries
  assert_eq(router.push(TestRoute::Project(id=3)), true)
  assert_eq(router.push(TestRoute::Project(id=4)), true)
  assert_eq(router.history_len(), 3)
  assert_true(transitions.contains("login"))
  assert_true(transitions.contains("project:4"))

  // Export & import history JSON
  let exported = router.export_history_json()
  let router2 = @ui_router.Router::new(TestRoute::Home, store_key="p19_import")
  assert_eq(router2.import_history_json(exported), true)
  assert_eq(router2.current_peek(), TestRoute::Project(id=4))
}

///|
test "Phase 19.2: push_async + before_each_async integrates with ui_protocol pending async tasks" {
  @ui_protocol.reset_bridge()
  let pending_tasks = Ref(0)
  @ui_protocol.set_async_task_hooks(
    Some(fn() { pending_tasks.val += 1 }),
    Some(fn() { pending_tasks.val -= 1 }),
  )
  let router = @ui_router.Router::new(TestRoute::Home, store_key="p19_async")
  let pending_resolver : Ref[((@ui_router.GuardDecision[TestRoute]) -> Unit)?] = Ref(
    None,
  )
  router.before_each_async(fn(_from, _to, resolve) {
    pending_resolver.val = Some(resolve)
  })
  let completed : Ref[Bool?] = Ref(None)
  router.push_async(TestRoute::Project(id=77), on_complete=fn(ok) {
    completed.val = Some(ok)
  })
  assert_eq(pending_tasks.val, 1)
  assert_eq(completed.val, None)
  pending_resolver.val.unwrap()(@ui_router.GuardDecision::Allow)
  assert_eq(pending_tasks.val, 0)
  assert_eq(completed.val, Some(true))
  assert_eq(router.current_peek(), TestRoute::Project(id=77))
  @ui_protocol.set_async_task_hooks(None, None)
}

///|
test "Phase 19.2: stack_outlet defers exit disposal via schedule_exit_transition" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let router = @ui_router.Router::new(TestRoute::Home, store_key="p19_stack")
  let home_cleaned = Ref(false)
  let (_, root_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.stack_outlet(
      router,
      render=fn(r) {
        match r {
          Home => {
            @ui_reactive.on_cleanup(fn() { home_cleaned.val = true })
            @ui_dsl.text("Home")
          }
          _ => @ui_dsl.text("Other")
        }
      },
      exit_transition=@ui_protocol.Transition::Tween(
        duration_ms=180.0,
        easing=@ui_protocol.Easing::EaseOut,
      ),
    )
  })
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(router.push(TestRoute::Project(id=5)), true)
  // Old route must still be exiting, NOT immediately disposed!
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_eq(home_cleaned.val, false)

  // Halfway through animation: still exiting
  let _ = @ui_dsl.tick_exiting_transitions(100.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_eq(home_cleaned.val, false)

  // Settle exit animation: old scope now disposes
  let completed = @ui_dsl.tick_exiting_transitions(100.0)
  assert_eq(completed, 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(home_cleaned.val, true)
  root_scope.dispose()
}

///|
test "Phase 19.2: provide_router, use_router, use_navigation, and router_link" {
  @ui_protocol.reset_bridge()
  let router_ctx : @ui_router.RouterContext[TestRoute] = @ui_router.create_router_context()
  let router = @ui_router.Router::new(TestRoute::Home, store_key="p19_ctx")
  let found_router = Ref(false)
  let found_nav = Ref(false)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_router.provide_router(router_ctx, router, fn() {
      found_router.val = @ui_router.use_router(router_ctx) is Some(_)
      found_nav.val = @ui_router.use_navigation() is Some(_)
      let _ = @ui_router.router_link(
        router,
        to=TestRoute::Project(id=9),
        label="Project 9",
        test_id="nav-p9",
      )
    })
  })
  assert_eq(found_router.val, true)
  assert_eq(found_nav.val, true)
  scope.dispose()
}

///|
test "Phase 19.2: TabWorkspace pin, dirty, close_tab LRU remap, close_others, close_right, reorder, and on_before_close" {
  let ws : @ui_router.TabWorkspace[TestRoute] = @ui_router.TabWorkspace::new(
    initial_tabs=[
      TestRoute::Home,
      TestRoute::Project(id=1),
      TestRoute::Project(id=2),
    ],
    max_kept_alive=3,
    store_key="p19_tabs_full",
  )
  // Pin tab 0 (Home) so LRU eviction skips it
  assert_eq(ws.pin_tab(0), true)
  assert_eq(ws.is_pinned(0), true)
  // Touch tab 2, leaving tab 1 as least-recently-used unpinned tab
  assert_eq(ws.activate_tab(2), true)
  let _ = ws.open_tab(TestRoute::Project(id=3), title="P3")
  // Tab 1 should have been evicted, NOT pinned tab 0!
  assert_eq(ws.tabs.peek()[0], TestRoute::Home)
  assert_eq(ws.tabs.peek()[1], TestRoute::Project(id=2))
  assert_eq(ws.tabs.peek()[2], TestRoute::Project(id=3))

  // Close guard blocks closing dirty tab unless force=true
  assert_eq(ws.set_tab_dirty(2, true), true)
  assert_eq(ws.is_tab_dirty(2), true)
  ws.on_before_close(fn(_idx, entry) { !entry.dirty })
  assert_eq(ws.close_tab(2), false)
  assert_eq(ws.tabs.peek().length(), 3)

  // Reorder tab 2 (active) to index 1 -> active_index follows to 1
  assert_eq(ws.reorder_tab(2, 1), true)
  assert_eq(ws.tabs.peek()[1], TestRoute::Project(id=3))
  assert_eq(ws.active_index.peek(), 1)

  // close_tabs_to_right closes unpinned tab 2 (Project 2)
  assert_eq(ws.close_tabs_to_right(1), 1)
  assert_eq(ws.tabs.peek().length(), 2)

  // Force-close dirty tab 1
  assert_eq(ws.close_tab(1, force=true), true)
  assert_eq(ws.tabs.peek().length(), 1)
  // Close index 0 before an active index works and remaps LRU cleanly
  assert_eq(ws.unpin_tab(0), true)
  let _ = ws.open_tab(TestRoute::Project(id=10))
  let _ = ws.open_tab(TestRoute::Project(id=11))
  assert_eq(ws.active_index.peek(), 2)
  assert_eq(ws.close_tab(0), true)
  // Active tab stayed on Project(11) -> index shifted from 2 to 1!
  assert_eq(ws.active_index.peek(), 1)
  assert_eq(ws.active_route(), Some(TestRoute::Project(id=11)))
  for idx in ws.lru_order {
    assert_true(idx >= 0 && idx < ws.tabs.peek().length())
  }
}

///|
test "keyed_outlet keeps subtree mounted when key stays equal and animates when key changes" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let saw_enter_offset = Ref(false)
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::SetTransform(transform~, ..) &&
      transform.tx == (12.0 : Float) &&
      transform.ty == (6.0 : Float) {
      saw_enter_offset.val = true
    }
  })

  let router = @ui_router.Router::new(
    TestRoute::Project(id=1),
    store_key="p20_keyed",
  )
  let project_mounts = Ref(0)
  let project_cleanups = Ref(0)
  let settings_mounts = Ref(0)
  let settings_cleanups = Ref(0)
  let section_of = fn(r : TestRoute) -> String {
    match r {
      Project(..) => "project"
      Settings(..) => "settings"
      Home => "home"
      Login => "login"
    }
  }
  let tr = @ui_protocol.Transition::Tween(
    duration_ms=180.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let (_, root_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.keyed_outlet(
      router,
      key=section_of,
      enter_transition=tr,
      enter_tx=12.0,
      enter_ty=6.0,
      exit_transition=tr,
      exit_tx=-10.0,
      exit_ty=-4.0,
      render=fn(sec) {
        if sec == "project" {
          project_mounts.val += 1
          @ui_reactive.on_cleanup(fn() { project_cleanups.val += 1 })
          @ui_dsl.text("Project Shell")
        } else {
          settings_mounts.val += 1
          @ui_reactive.on_cleanup(fn() { settings_cleanups.val += 1 })
          @ui_dsl.text("Settings Shell")
        }
      },
    )
  })
  assert_eq(project_mounts.val, 1)
  assert_eq(project_cleanups.val, 0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(saw_enter_offset.val, false)

  // Navigating within the same section key ("project") must NOT remount or animate.
  assert_eq(router.push(TestRoute::Project(id=2)), true)
  assert_eq(router.push(TestRoute::Project(id=3)), true)
  assert_eq(project_mounts.val, 1)
  assert_eq(project_cleanups.val, 0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(saw_enter_offset.val, false)

  // Navigating to a different section key ("settings") remounts and plays enter/exit transitions.
  assert_eq(router.push(TestRoute::Settings(section="general")), true)
  assert_eq(settings_mounts.val, 1)
  assert_eq(project_cleanups.val, 0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_eq(saw_enter_offset.val, true)

  // Halfway through exit transition: old subtree still alive.
  let _ = @ui_dsl.tick_exiting_transitions(100.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_eq(project_cleanups.val, 0)

  // Exit transition settles: old subtree disposes.
  let completed = @ui_dsl.tick_exiting_transitions(100.0)
  assert_eq(completed, 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(project_cleanups.val, 1)

  // Inner navigation within "settings" keeps Settings Shell mounted.
  assert_eq(router.push(TestRoute::Settings(section="appearance")), true)
  assert_eq(settings_mounts.val, 1)
  assert_eq(settings_cleanups.val, 0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  root_scope.dispose()
  assert_eq(settings_cleanups.val, 1)
  @ui_protocol.clear_direct_sink()
}

///|
test "nested_outlet supports enter/exit transitions and defers old branch disposal" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let saw_enter_ty = Ref(false)
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::SetTransform(transform~, ..) &&
      transform.ty == (10.0 : Float) {
      saw_enter_ty.val = true
    }
  })

  let router = @ui_router.Router::new(
    TestRoute::Settings(section="general"),
    store_key="p20_nested",
  )
  let general_cleaned = Ref(false)
  let security_cleaned = Ref(false)
  let fallback_mounts = Ref(0)
  let tr = @ui_protocol.Transition::Tween(
    duration_ms=160.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let (_, root_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.nested_outlet(
      router,
      match_branch=fn(r) {
        match r {
          Settings(section~) => Some(section)
          _ => None
        }
      },
      render=fn(sec) {
        if sec == "general" {
          @ui_reactive.on_cleanup(fn() { general_cleaned.val = true })
        } else if sec == "security" {
          @ui_reactive.on_cleanup(fn() { security_cleaned.val = true })
        }
        @ui_dsl.text(sec)
      },
      fallback=fn() {
        fallback_mounts.val += 1
        @ui_dsl.text("No Settings")
      },
      enter_transition=tr,
      enter_ty=10.0,
      exit_transition=tr,
      exit_ty=-8.0,
    )
  })
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(general_cleaned.val, false)

  // Switch inner branch: general -> security triggers enter & deferred exit transition.
  assert_eq(router.push(TestRoute::Settings(section="security")), true)
  assert_eq(saw_enter_ty.val, true)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_eq(general_cleaned.val, false)

  let _ = @ui_dsl.tick_exiting_transitions(80.0)
  assert_eq(general_cleaned.val, false)
  let done1 = @ui_dsl.tick_exiting_transitions(100.0)
  assert_eq(done1, 1)
  assert_eq(general_cleaned.val, true)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Switch to non-matching route: falls back and animates exit of security branch.
  assert_eq(router.push(TestRoute::Home), true)
  assert_eq(fallback_mounts.val, 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_eq(security_cleaned.val, false)
  let done2 = @ui_dsl.tick_exiting_transitions(180.0)
  assert_eq(done2, 1)
  assert_eq(security_cleaned.val, true)

  root_scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "nested_outlet without transitions remains backwards-compatible with immediate disposal" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let router = @ui_router.Router::new(
    TestRoute::Settings(section="a"),
    store_key="p20_nested_plain",
  )
  let a_cleaned = Ref(false)
  let b_mounts = Ref(0)
  let (_, root_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.nested_outlet(
      router,
      match_branch=fn(r) {
        match r {
          Settings(section~) => Some(section)
          _ => None
        }
      },
      render=fn(sec) {
        if sec == "a" {
          @ui_reactive.on_cleanup(fn() { a_cleaned.val = true })
        } else if sec == "b" {
          b_mounts.val += 1
        }
        @ui_dsl.text(sec)
      },
    )
  })
  assert_eq(a_cleaned.val, false)
  assert_eq(router.push(TestRoute::Settings(section="b")), true)
  assert_eq(a_cleaned.val, true)
  assert_eq(b_mounts.val, 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  root_scope.dispose()
}

///|
test "Vue Router-grade guards: on_before_each, before_enter, before_resolve, on_after_each, on_error, and unsubscribe" {
  let router = @ui_router.Router::new(
    TestRoute::Home,
    store_key="vue_guards_order",
  )
  let order : Array[String] = []
  let errors : Array[String] = []

  let unsub_err = router.on_error(fn(_from, _to, reason) { errors.push(reason) })
  let unsub_before = router.on_before_each(fn(_from, _to) {
    order.push("before_each")
    @ui_router.GuardDecision::Allow
  })
  let unsub_enter = router.before_enter(fn(to) { to is Settings(..) }, fn(
    _from,
    _to,
  ) {
    order.push("before_enter")
    @ui_router.GuardDecision::Allow
  })
  let unsub_resolve = router.before_resolve(fn(_from, _to) {
    order.push("before_resolve")
    @ui_router.GuardDecision::Allow
  })
  let unsub_after = router.on_after_each(fn(_from, _to) {
    order.push("after_each")
  })

  // Navigating to Settings triggers full Vue Router order:
  // before_each -> before_enter -> before_resolve -> commit -> after_each
  assert_eq(router.push(TestRoute::Settings(section="general")), true)
  assert_eq(order, [
    "before_each", "before_enter", "before_resolve", "after_each",
  ])
  assert_eq(errors.length(), 0)

  // Navigating to Project does NOT trigger Settings-only before_enter
  order.clear()
  assert_eq(router.push(TestRoute::Project(id=1)), true)
  assert_eq(order, ["before_each", "before_resolve", "after_each"])

  // Unsubscribe removable hooks (and confirm idempotency)
  unsub_before()
  unsub_before()
  unsub_enter()
  unsub_resolve()
  unsub_after()

  order.clear()
  assert_eq(router.push(TestRoute::Settings(section="security")), true)
  assert_eq(order.length(), 0)

  // Verify on_error triggers with exact stage reason on Deny & redirect limit
  let unsub_deny_enter = router.before_enter(fn(to) { to is Project(..) }, fn(
    _from,
    _to,
  ) {
    @ui_router.GuardDecision::Deny
  })
  assert_eq(router.push(TestRoute::Project(id=99)), false)
  assert_eq(errors, ["before_enter"])
  unsub_deny_enter()

  let unsub_deny_resolve = router.before_resolve(fn(_from, _to) {
    @ui_router.GuardDecision::Deny
  })
  assert_eq(router.push(TestRoute::Project(id=100)), false)
  assert_eq(errors, ["before_enter", "before_resolve"])
  unsub_deny_resolve()

  // Redirect loop hits redirect_limit and fires on_error("redirect_limit")
  let unsub_loop = router.on_before_each(fn(_from, to) {
    match to {
      Login => @ui_router.GuardDecision::Redirect(TestRoute::Home)
      _ => @ui_router.GuardDecision::Redirect(TestRoute::Login)
    }
  })
  assert_eq(router.push(TestRoute::Login), false)
  assert_eq(errors, ["before_enter", "before_resolve", "redirect_limit"])
  unsub_loop()
  unsub_err()
}

///|
test "Vue Router guards apply to replace, back, forward, push_async, and use_before_leave" {
  @ui_protocol.reset_bridge()
  let router_ctx : @ui_router.RouterContext[TestRoute] = @ui_router.create_router_context()
  let router = @ui_router.Router::new(
    TestRoute::Home,
    store_key="vue_guards_nav_ops",
  )
  let errors : Array[String] = []
  let _ = router.on_error(fn(_from, _to, reason) { errors.push(reason) })

  assert_eq(router.push(TestRoute::Project(id=1)), true)
  assert_eq(router.push(TestRoute::Project(id=2)), true)

  // before_resolve blocks replace/back/forward cleanly
  let block_resolve = Ref(true)
  let unsub_res = router.before_resolve(fn(_from, _to) {
    if block_resolve.val {
      @ui_router.GuardDecision::Deny
    } else {
      @ui_router.GuardDecision::Allow
    }
  })
  assert_eq(router.replace(TestRoute::Settings(section="x")), false)
  assert_eq(router.back(), false)
  assert_eq(router.current_peek(), TestRoute::Project(id=2))
  assert_eq(errors, ["before_resolve", "before_resolve"])
  block_resolve.val = false
  assert_eq(router.back(), true)
  assert_eq(router.current_peek(), TestRoute::Project(id=1))
  // Block forward via before_enter
  let unsub_enter = router.before_enter(
    fn(to) { to == TestRoute::Project(id=2) },
    fn(_from, _to) { @ui_router.GuardDecision::Deny },
  )
  assert_eq(router.forward(), false)
  assert_eq(router.current_peek(), TestRoute::Project(id=1))
  assert_eq(errors[2], "before_enter")
  unsub_enter()
  assert_eq(router.forward(), true)
  assert_eq(router.current_peek(), TestRoute::Project(id=2))
  unsub_res()

  // use_before_leave reads router from context and auto-cleans up with scope
  let dirty = Ref(true)
  let (_, form_scope) = @ui_reactive.with_scope(fn() {
    @ui_router.provide_router(router_ctx, router, fn() {
      @ui_router.use_before_leave(router_ctx, fn(_from, _to) { !dirty.val })
    })
  })
  assert_eq(router.replace(TestRoute::Home), false)
  assert_eq(errors[3], "before_leave")
  form_scope.dispose()
  assert_eq(router.replace(TestRoute::Home), true)
  assert_eq(router.current_peek(), TestRoute::Home)

  // push_async runs before_each_async BEFORE before_resolve
  let trace : Array[String] = []
  let resolver : Ref[((@ui_router.GuardDecision[TestRoute]) -> Unit)?] = Ref(
    None,
  )
  router.before_each_async(fn(_from, _to, resolve) {
    trace.push("async")
    resolver.val = Some(resolve)
  })
  let unsub_res2 = router.before_resolve(fn(_from, _to) {
    trace.push("before_resolve")
    @ui_router.GuardDecision::Allow
  })
  let done = Ref(false)
  router.push_async(TestRoute::Settings(section="async"), on_complete=fn(ok) {
    done.val = ok
  })
  assert_eq(trace, ["async"])
  assert_eq(done.val, false)
  resolver.val.unwrap()(@ui_router.GuardDecision::Allow)
  assert_eq(trace, ["async", "before_resolve"])
  assert_eq(done.val, true)
  assert_eq(router.current_peek(), TestRoute::Settings(section="async"))
  unsub_res2()
}

///|
test "keyed_outlet directional order slides left on forward and right on backward" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let enter_txs : Array[Float] = []
  let exit_txs : Array[Float] = []
  let saw_absolute_exit = Ref(false)
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        if transform.tx != (0.0 : Float) {
          enter_txs.push(transform.tx)
        }
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        if transform.tx != (0.0 : Float) {
          exit_txs.push(transform.tx)
        }
      @ui_protocol.Command::SetLayoutStyle(style~, ..) =>
        if style.position == Some(@ui_protocol.PositionMode::Absolute) &&
          style.top == Some((0.0 : Float)) &&
          style.left == Some((0.0 : Float)) &&
          style.right == Some((0.0 : Float)) &&
          style.bottom == Some((0.0 : Float)) {
          saw_absolute_exit.val = true
        }
      _ => ()
    }
  })

  let router = @ui_router.Router::new(
    TestRoute::Home,
    store_key="p21_dir_keyed",
  )
  let tr = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let rank_of = fn(k : String) -> Int32 {
    if k == "home" {
      0
    } else if k == "docs" {
      1
    } else if k == "components" {
      2
    } else {
      3
    }
  }
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.keyed_outlet(
      router,
      key=fn(r) {
        match r {
          Home => "home"
          Project(id=1) => "docs"
          Project(id=2) => "components"
          _ => "labs"
        }
      },
      order=rank_of,
      slide_distance=56.0,
      enter_transition=tr,
      exit_transition=tr,
      render=fn(sec) { @ui_dsl.text(sec) },
    )
  })
  assert_eq(enter_txs.length(), 0)
  assert_eq(exit_txs.length(), 0)

  // Forward: home(0) -> components(2): outgoing exits LEFT (-56), incoming enters from RIGHT (+56)
  assert_eq(router.push(TestRoute::Project(id=2)), true)
  assert_eq(saw_absolute_exit.val, true)
  assert_eq(exit_txs, [(-56.0 : Float)])
  assert_eq(enter_txs, [(56.0 : Float)])

  // Backward: components(2) -> docs(1): outgoing exits RIGHT (+56), incoming enters from LEFT (-56)
  enter_txs.clear()
  exit_txs.clear()
  assert_eq(router.push(TestRoute::Project(id=1)), true)
  assert_eq(exit_txs, [(56.0 : Float)])
  assert_eq(enter_txs, [(-56.0 : Float)])

  // Settle both exiting transitions
  let _ = @ui_dsl.tick_exiting_transitions(250.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "nested_outlet supports directional order slide transitions" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let enter_txs : Array[Float] = []
  let exit_txs : Array[Float] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        if transform.tx != (0.0 : Float) {
          enter_txs.push(transform.tx)
        }
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        if transform.tx != (0.0 : Float) {
          exit_txs.push(transform.tx)
        }
      _ => ()
    }
  })

  let router = @ui_router.Router::new(
    TestRoute::Settings(section="general"),
    store_key="p21_dir_nested",
  )
  let tr = @ui_protocol.Transition::Tween(
    duration_ms=160.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.nested_outlet(
      router,
      match_branch=fn(r) {
        match r {
          Settings(section~) => Some(section)
          _ => None
        }
      },
      render=fn(sec) { @ui_dsl.text(sec) },
      order=fn(sec) { if sec == "general" { 0 } else { 1 } },
      slide_distance=40.0,
      enter_transition=tr,
      exit_transition=tr,
    )
  })

  // Forward: general(0) -> security(1)
  assert_eq(router.push(TestRoute::Settings(section="security")), true)
  assert_eq(exit_txs, [(-40.0 : Float)])
  assert_eq(enter_txs, [(40.0 : Float)])

  // Backward: security(1) -> general(0)
  enter_txs.clear()
  exit_txs.clear()
  assert_eq(router.push(TestRoute::Settings(section="general")), true)
  assert_eq(exit_txs, [(40.0 : Float)])
  assert_eq(enter_txs, [(-40.0 : Float)])

  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "nested_outlet supports directional vertical slide transitions matching menu order" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let enter_tys : Array[Float] = []
  let exit_tys : Array[Float] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        if transform.ty != (0.0 : Float) {
          enter_tys.push(transform.ty)
        }
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        if transform.ty != (0.0 : Float) {
          exit_tys.push(transform.ty)
        }
      _ => ()
    }
  })

  let router = @ui_router.Router::new(
    TestRoute::Settings(section="intro"),
    store_key="p22_vert_nested",
  )
  let tr = @ui_protocol.Transition::Tween(
    duration_ms=160.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_router.nested_outlet(
      router,
      match_branch=fn(r) {
        match r {
          Settings(section~) => Some(section)
          _ => None
        }
      },
      render=fn(sec) { @ui_dsl.text(sec) },
      order=fn(sec) { if sec == "intro" { 0 } else { 1 } },
      slide_axis=@ui_router.SlideAxis::Vertical,
      slide_distance=44.0,
      enter_transition=tr,
      exit_transition=tr,
    )
  })

  // Moving DOWN menu (0 -> 1): outgoing exits UP (-44.0), incoming enters from BELOW (+44.0)
  assert_eq(router.push(TestRoute::Settings(section="quickstart")), true)
  assert_eq(exit_tys, [(-44.0 : Float)])
  assert_eq(enter_tys, [(44.0 : Float)])

  // Moving UP menu (1 -> 0): outgoing exits DOWN (+44.0), incoming enters from ABOVE (-44.0)
  enter_tys.clear()
  exit_tys.clear()
  assert_eq(router.push(TestRoute::Settings(section="intro")), true)
  assert_eq(exit_tys, [(44.0 : Float)])
  assert_eq(enter_tys, [(-44.0 : Float)])

  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
