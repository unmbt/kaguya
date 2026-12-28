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
