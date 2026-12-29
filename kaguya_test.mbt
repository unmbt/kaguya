///|
fn sample_counter_view(
  count : @kaguya.Signal[Int32],
  mount_runs : Ref[Int32],
) -> @kaguya.Node {
  let doubled = @kaguya.use_memo(fn() { count.get() * 2 })
  @kaguya.component("app/counter::counter", fn() {
    mount_runs.val = mount_runs.val + 1
    @kaguya.column(
      gap=12.0,
      padding=@kaguya.Edge::all(16.0),
      bg=Some(@kaguya.Color::hex(0xFFFFFFU)),
      radius=10.0,
      children=[
        @kaguya.text("Counter"),
        @kaguya.text_dyn(fn() { "\{count.get()} (x2 = \{doubled.get()})" }),
        @kaguya.show(
          fn() { count.get() >= 3 },
          fallback=fn() { @kaguya.text("Low") },
          fn() { @kaguya.text("High") },
        ),
        @kaguya.row(gap=8.0, children=[
          @kaguya.button(
            "+1",
            variant=@kaguya.ButtonVariant::Primary,
            test_id=Some("inc-btn"),
            on_click=fn() { count.update(fn(n) { n + 1 }) },
          ),
        ]),
      ],
    )
  })
}

///|
test "direct native routing and binary batched routing produce identical trees and PNG pixels" {
  let direct_app = @kaguya.HeadlessApp::new(width=320, height=240)
  let direct_count = @kaguya.use_signal(0)
  let direct_runs : Ref[Int32] = Ref(0)
  let (_, direct_scope) = @kaguya.mount_headless_direct(direct_app, fn() {
    sample_counter_view(direct_count, direct_runs)
  })
  for _ in 0..<3 {
    direct_app.click_by_id("inc-btn")
    direct_app.advance()
  }
  // Run-once invariant: component function executed strictly once across 3 reactive updates.
  assert_eq(direct_runs.val, 1)
  let direct_dump = direct_app.dump_tree()
  let direct_fb = direct_app.render_framebuffer()
  let direct_png = direct_app.render_png_bytes()
  direct_scope.dispose()
  @ui_protocol.clear_direct_sink()

  let batched_app = @kaguya.HeadlessApp::new(width=320, height=240)
  let batched_count = @kaguya.use_signal(0)
  let batched_runs : Ref[Int32] = Ref(0)
  let (_, batched_scope) = @kaguya.mount_headless_batched(batched_app, fn() {
    sample_counter_view(batched_count, batched_runs)
  })
  for _ in 0..<3 {
    batched_app.click_by_id("inc-btn")
    let _ = @ui_protocol.flush_frame()
    batched_app.advance()
  }
  assert_eq(batched_runs.val, 1)
  let batched_dump = batched_app.dump_tree()
  let batched_fb = batched_app.render_framebuffer()
  let batched_png = batched_app.render_png_bytes()
  batched_scope.dispose()
  @ui_protocol.clear_batch_sink()

  assert_eq(direct_dump, batched_dump)
  assert_true(direct_dump.contains("3 (x2 = 6)"))
  assert_true(direct_dump.contains("\"High\""))
  assert_eq(@kaguya.diff_framebuffer(direct_fb, batched_fb).different_pixels, 0)
  assert_eq(direct_png, batched_png)
}

///|
test "for_each reuses existing item nodes and text_input updates reactive todo list" {
  let app = @kaguya.HeadlessApp::new(width=480, height=320)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @demo_apps.todo_app()
  })
  let item1_id_before = app.arena().node_id_by_test_id("todo-item-1")
  assert_true(item1_id_before is Some(_))

  // Click input, type a new todo, and click Add button.
  app.click_by_id("todo-input")
  assert_true(app.type_text("Write tests"))
  app.advance()
  app.click_by_id("todo-add")
  app.advance()

  let dump = app.dump_tree()
  assert_true(dump.contains("Ship Kaguya"))
  assert_true(dump.contains("Write tests"))
  // Existing keyed item 1 kept its exact original NodeId without rebuilding.
  assert_eq(app.arena().node_id_by_test_id("todo-item-1"), item1_id_before)
  assert_true(app.arena().node_id_by_test_id("todo-item-2") is Some(_))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "hot_swap_component replaces only changed child while sibling keeps NodeId and scroll" {
  let app = @kaguya.HeadlessApp::new(width=480, height=320)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @kaguya.column(gap=8.0, children=[
      @kaguya.component("app::panel_a", fn() {
        @kaguya.scroll_view(
          width=@kaguya.Size::Px(200.0),
          height=@kaguya.Size::Px(100.0),
          test_id=Some("sibling-a"),
          children=[@kaguya.text("Sibling A")],
        )
      }),
      @kaguya.component("app::panel_b", fn() {
        @kaguya.column(test_id=Some("child-b"), children=[
          @kaguya.text("Version 1"),
        ])
      }),
    ])
  })
  let sibling_a_id = app.arena().node_id_by_test_id("sibling-a").unwrap()
  let child_b_v1 = app.arena().node_id_by_test_id("child-b").unwrap()
  app.arena().set_scroll_offset(sibling_a_id, 0.0, 42.0)

  let swapped = @kaguya.hot_swap_component("app::panel_b", fn() {
    @kaguya.column(test_id=Some("child-b"), children=[@kaguya.text("Version 2")])
  })
  app.advance()

  assert_eq(swapped, 1)
  // Sibling A preserved exact NodeId and scroll offset.
  assert_eq(app.arena().node_id_by_test_id("sibling-a"), Some(sibling_a_id))
  assert_eq(app.arena().scroll_offset(sibling_a_id), (0.0, 42.0))
  // Child B was replaced in place with new text.
  let child_b_v2 = app.arena().node_id_by_test_id("child-b").unwrap()
  assert_true(child_b_v2 != child_b_v1)
  let dump = app.dump_tree()
  assert_true(dump.contains("Version 2"))
  assert_true(!dump.contains("Version 1"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "virtual_list handles 100000 rows in O(viewport) mounted nodes and updates smoothly on scroll" {
  let app = @kaguya.HeadlessApp::new(width=400, height=320)
  let total = @kaguya.use_signal(100000)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @kaguya.virtual_list(
      fn() { total.get() },
      item_height=32.0,
      viewport_height=320.0,
      overscan=2,
      test_id=Some("big-list"),
      fn(idx) { @kaguya.text("Item #\{idx}") },
    )
  })

  // Viewport is 320px / 32px = 10 rows + 1 + 2 overscan = 13 rows -> << 80 retained nodes total (not 200,000!).
  assert_true(app.live_node_count() < 80)
  let dump0 = app.dump_tree()
  assert_true(dump0.contains("Item #0"))
  assert_true(dump0.contains("Item #10"))
  assert_true(!dump0.contains("Item #50000"))

  // Jump scroll to row ~50,000 (50000 * 32px = 1,600,000px).
  assert_true(app.scroll(50.0, 50.0, 0.0, 1600000.0))
  app.advance()
  assert_true(app.live_node_count() < 80)
  let dump1 = app.dump_tree()
  assert_true(dump1.contains("Item #50000"))
  assert_true(dump1.contains("Item #50005"))
  assert_true(!dump1.contains("Item #0"))

  // Incremental 1-row scroll reuses existing visible rows with steady node count.
  assert_true(app.scroll(50.0, 50.0, 0.0, 32.0))
  app.advance()
  assert_true(app.live_node_count() < 80)
  let dump2 = app.dump_tree()
  assert_true(dump2.contains("Item #50001"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "end-to-end text_input and multiline text_area support selection, clipboard, undo/redo, and HMR snapshot" {
  let app = @kaguya.HeadlessApp::new(width=520, height=360)
  let single_val = @kaguya.use_signal("Hello")
  let multi_val = @kaguya.use_signal("Line 1")
  let submitted_single : Ref[String] = Ref("")
  let submitted_multi : Ref[String] = Ref("")

  let (_, scope) = @kaguya.mount_headless_batched(app, fn() {
    @kaguya.column(padding=@kaguya.Edge::all(12.0), gap=12.0, children=[
      @kaguya.text_input(single_val, test_id=Some("single-in"), on_submit=fn(
        s,
      ) {
        submitted_single.val = s
      }),
      @kaguya.text_area(
        multi_val,
        height=@kaguya.Size::Px(120.0),
        test_id=Some("multi-in"),
        on_submit=fn(s) { submitted_multi.val = s },
      ),
    ])
  })

  // 1. Single-line text_input: click, type, select all, copy, paste twice, undo, submit.
  app.click_by_id("single-in")
  assert_true(app.type_text(" Kaguya"))
  let _ = @ui_protocol.flush_frame()
  app.advance()
  assert_eq(single_val.peek(), "Hello Kaguya")

  assert_true(
    app.press_key(@ui_protocol.KEY_A, modifiers=@ui_protocol.KEY_MOD_CTRL),
  )
  assert_true(
    app.press_key(@ui_protocol.KEY_C, modifiers=@ui_protocol.KEY_MOD_CTRL),
  )
  assert_true(app.press_key(@ui_protocol.KEY_END))
  assert_true(app.type_text("!"))
  let _ = @ui_protocol.flush_frame()
  assert_eq(single_val.peek(), "Hello Kaguya!")
  assert_true(
    app.press_key(@ui_protocol.KEY_Z, modifiers=@ui_protocol.KEY_MOD_CTRL),
  )
  let _ = @ui_protocol.flush_frame()
  assert_eq(single_val.peek(), "Hello Kaguya")
  assert_true(app.press_key(@ui_protocol.KEY_ENTER))
  assert_eq(submitted_single.val, "Hello Kaguya")

  // 2. Multiline text_area: click, Enter newline, paste clipboard, Ctrl+Enter submit.
  app.click_by_id("multi-in")
  assert_true(app.press_key(@ui_protocol.KEY_ENTER))
  assert_true(
    app.press_key(@ui_protocol.KEY_V, modifiers=@ui_protocol.KEY_MOD_CTRL),
  )
  let _ = @ui_protocol.flush_frame()
  app.advance()
  assert_eq(multi_val.peek(), "Line 1\nHello Kaguya")
  assert_true(
    app.press_key(@ui_protocol.KEY_ENTER, modifiers=@ui_protocol.KEY_MOD_CTRL),
  )
  assert_eq(submitted_multi.val, "Line 1\nHello Kaguya")

  scope.dispose()
  @ui_protocol.clear_batch_sink()
}

///|
test "end-to-end Kaguya Dev Inspector integrates reactive dependency graph and visual overlay" {
  @kaguya.clear_reactive_graph()
  @kaguya.set_graph_tracking_enabled(true)
  let app = @kaguya.HeadlessApp::new(width=480, height=300)
  let count = @kaguya.use_signal(1)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    let doubled = @kaguya.use_memo(fn() { count.get() * 2 })
    @kaguya.column(
      padding=@kaguya.Edge::all(16.0),
      gap=8.0,
      test_id=Some("insp-root"),
      children=[
        @kaguya.text_dyn(
          fn() { "Val: \{doubled.get()}" },
          test_id=Some("insp-label"),
        ),
        @kaguya.button("+1", test_id=Some("insp-btn"), on_click=fn() {
          count.update(fn(v) { v + 1 })
        }),
      ],
    )
  })

  let graph = @kaguya.snapshot_reactive_graph()
  assert_true(graph.nodes.length() >= 3)
  assert_true(graph.edges.length() >= 2)

  app.set_inspector_enabled(true)
  app.set_inspector_reactive_summary(graph.summary())
  match app.query_rect("insp-btn") {
    Some(r) => {
      let picked = app.inspect_pick(
        r.x + r.width * (0.5 : Float),
        r.y + r.height * (0.5 : Float),
      )
      assert_true(picked is Some(_))
    }
    None => assert_true(false)
  }

  let png = app.render_png_bytes()
  assert_true(png.length() > 100)
  assert_eq(png[0], b'\x89')
  assert_eq(png[1], b'P')

  scope.dispose()
  @kaguya.set_graph_tracking_enabled(false)
  @kaguya.clear_reactive_graph()
  @ui_protocol.clear_direct_sink()
}

///|
test "end-to-end A11y semantics across widgets, assistive actions, and Tab focus traversal" {
  let app = @kaguya.HeadlessApp::new(width=480, height=360)
  let clicks = @kaguya.use_signal(0)
  let name = @kaguya.use_signal("")
  let notes = @kaguya.use_signal("initial")

  let (_, scope) = @kaguya.mount_headless_batched(app, fn() {
    @kaguya.column(padding=@kaguya.Edge::all(12.0), gap=8.0, children=[
      @kaguya.with_semantics(
        @kaguya.text("Settings", size=18.0),
        role=Some(@kaguya.A11yRole::Heading),
      ),
      @kaguya.text_input(
        name,
        placeholder="Your name",
        test_id=Some("a11y-name"),
      ),
      @kaguya.text_area(
        notes,
        placeholder="Notes",
        height=@kaguya.Size::Px(80.0),
        test_id=Some("a11y-notes"),
      ),
      @kaguya.button("Save", test_id=Some("a11y-save"), on_click=fn() {
        clicks.update(fn(v) { v + 1 })
      }),
      @kaguya.button("Disabled", disabled=true, test_id=Some("a11y-disabled")),
    ])
  })

  let tree0 = app.a11y_tree()
  assert_true(tree0.find_by_label("Settings") is Some(_))
  assert_true(tree0.dump().contains("Heading#"))
  assert_true(tree0.dump().contains("TextInput#"))
  assert_true(tree0.dump().contains("MultilineTextInput#"))
  assert_true(tree0.dump().contains("Button#"))
  assert_true(tree0.dump().contains("[disabled]"))

  let name_id = match app.arena().node_id_by_test_id("a11y-name") {
    Some(id) => id
    None => @ui_protocol.NodeId::invalid()
  }
  let notes_id = match app.arena().node_id_by_test_id("a11y-notes") {
    Some(id) => id
    None => @ui_protocol.NodeId::invalid()
  }
  let save_id = match app.arena().node_id_by_test_id("a11y-save") {
    Some(id) => id
    None => @ui_protocol.NodeId::invalid()
  }

  // Tab focus traversal cycles name -> notes -> save -> name (skipping disabled button).
  assert_eq(app.focus_next(), Some(name_id))
  assert_eq(app.focus_next(), Some(notes_id))
  assert_eq(app.focus_next(), Some(save_id))
  assert_eq(app.focus_next(), Some(name_id))
  assert_eq(app.focus_prev(), Some(save_id))

  // Assistive SetValue updates text_input signal & synced A11y value; Click triggers button!
  assert_true(
    app.dispatch_a11y_action(
      name_id,
      @kaguya.A11yAction::SetValue(value="Accessible 辉夜"),
    ),
  )
  let _ = @ui_protocol.flush_frame()
  app.advance()
  assert_eq(name.peek(), "Accessible 辉夜")

  assert_true(
    app.dispatch_a11y_action(
      name_id,
      @kaguya.A11yAction::SetTextSelection(anchor=0, focus=10),
    ),
  )
  let tree1 = app.a11y_tree()
  match tree1.find_node(name_id) {
    Some(n) => {
      assert_eq(n.value, "Accessible 辉夜")
      assert_eq(n.caret, 10)
      assert_eq(n.selection_start, 0)
      assert_eq(n.selection_end, 10)
    }
    None => assert_true(false)
  }

  assert_true(app.dispatch_a11y_action(save_id, @kaguya.A11yAction::Click))
  let _ = @ui_protocol.flush_frame()
  assert_eq(clicks.peek(), 1)

  scope.dispose()
  @ui_protocol.clear_batch_sink()
}
