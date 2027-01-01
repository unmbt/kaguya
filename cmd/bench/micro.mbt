///|
/// Subsystem micro-benchmarks covering Phase 20 measurement blind spots:
/// - Reactive fan-out (200 subscribers)
/// - Keyed `for_each` (1,000 items mount / reverse / rotate)
/// - Binary protocol `CommandWriter` + `decode_batch` throughput
/// - Text wrap / Ellipsis / Scroll + synthetic `pointer_move` hit-test sweep
pub fn run_micro_benchmarks() -> Unit {
  @engine_core.install_deterministic_headless_font()
  println(
    "================================================================================",
  )
  println("  Kaguya Phase 20 Subsystem Micro-Benchmarks")
  println(
    "================================================================================",
  )
  bench_reactive_fanout()
  bench_protocol_codec()
  bench_keyed_for_each()
  bench_text_ellipsis_and_pointer()
  println(
    "================================================================================",
  )
}

///|
fn bench_reactive_fanout() -> Unit {
  let sig = @ui_reactive.use_signal(0)
  let acc = Ref(0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    for i in 0..<200 {
      let idx = i
      let _ = @ui_reactive.use_effect(fn() {
        acc.val = acc.val + sig.get() + idx
      })
    }
  })
  let t0 = @platform_window.monotonic_ms()
  for step in 1..<=200 {
    sig.set(step)
  }
  let elapsed = @platform_window.monotonic_ms() - t0
  scope.dispose()
  println(
    "[micro] reactive_fanout (200 subs x 200 updates): \{fmt_fixed(elapsed, 2)} ms (acc=\{acc.val})",
  )
}

///|
fn bench_protocol_codec() -> Unit {
  let t0 = @platform_window.monotonic_ms()
  let mut total_bytes = 0
  let mut total_cmds = 0
  for iter in 0..<50 {
    let w = @ui_protocol.CommandWriter::new()
    for i in 0..<1000 {
      let nid = @ui_protocol.NodeId::new((i + 1).reinterpret_as_uint())
      w.write_command(
        @ui_protocol.Command::SetText(
          id=nid,
          content="Row #\{iter}-\{i} status ok",
        ),
      )
    }
    let bytes = w.finish()
    total_bytes = total_bytes + bytes.length()
    let cmds = @ui_protocol.decode_batch(bytes).1 catch { _ => [] }
    total_cmds = total_cmds + cmds.length()
  }
  let elapsed = @platform_window.monotonic_ms() - t0
  println(
    "[micro] protocol_codec (50 batches x 1000 cmds, \{total_bytes / 1024} KiB): \{fmt_fixed(elapsed, 2)} ms (cmds=\{total_cmds})",
  )
}

///|
fn bench_keyed_for_each() -> Unit {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  let engine = @engine_core.HeadlessApp::new(width=1280, height=720)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })

  let initial : Array[Int32] = Array(capacity=1000)
  for i in 0..<1000 {
    initial.push(i)
  }
  let items = @ui_reactive.use_signal(initial)

  let t_mount0 = @platform_window.monotonic_ms()
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=[
        @ui_dsl.for_each(fn() { items.get() }, key=fn(x) { "k-\{x}" }, fn(x) {
          @ui_dsl.row(height=@ui_protocol.Size::Px(24.0), children=[
            @ui_dsl.text("Item #\{x}", size=12.0),
          ])
        }),
      ],
    )
  })
  engine.advance(ms=0.0)
  let mount_ms = @platform_window.monotonic_ms() - t_mount0

  let reversed : Array[Int32] = Array(capacity=1000)
  for i in 0..<1000 {
    reversed.push(999 - i)
  }
  let t_rev0 = @platform_window.monotonic_ms()
  items.set(reversed)
  engine.advance(ms=0.0)
  let rev_ms = @platform_window.monotonic_ms() - t_rev0

  let rotated : Array[Int32] = Array(capacity=1000)
  for i in 0..<1000 {
    rotated.push((i + 137) % 1000)
  }
  let t_rot0 = @platform_window.monotonic_ms()
  items.set(rotated)
  engine.advance(ms=0.0)
  let rot_ms = @platform_window.monotonic_ms() - t_rot0

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  println(
    "[micro] keyed_for_each (1000 items): mount=\{fmt_fixed(mount_ms, 2)} ms | reverse=\{fmt_fixed(rev_ms, 2)} ms | rotate=\{fmt_fixed(rot_ms, 2)} ms",
  )
}

///|
fn bench_text_ellipsis_and_pointer() -> Unit {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  let engine = @engine_core.HeadlessApp::new(width=1280, height=720)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let rows : Array[@ui_dsl.Node] = Array(capacity=40)
    for r in 0..<40 {
      let cells : Array[@ui_dsl.Node] = Array(capacity=6)
      for c in 0..<6 {
        cells.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(160.0),
            height=@ui_protocol.Size::Px(28.0),
            padding=@ui_protocol.Edge::all(4.0),
            children=[
              @ui_dsl.text(
                "Ellipsis bench cell R\{r}C\{c} — long descriptive text payload that truncates cleanly",
                size=12.0,
                overflow=@ui_protocol.TextOverflow::Ellipsis,
              ),
            ],
          ),
        )
      }
      rows.push(
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(28.0),
          children=cells,
        ),
      )
    }
    @ui_dsl.scroll_container(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=rows,
    )
  })
  engine.advance(ms=0.0)
  let _ = engine.build_display_list()
  let tcs0 = engine.text_cache_stats()

  // 120 display-list builds (simulating 1 second at 120Hz of steady-state ellipsis cells)
  let t_dl0 = @platform_window.monotonic_ms()
  let mut ops_count = 0
  for _ in 0..<120 {
    ops_count = engine.build_display_list().length()
  }
  let dl_ms = @platform_window.monotonic_ms() - t_dl0
  let tcs1 = engine.text_cache_stats()

  // 400 synthetic pointer_move sweeps across the grid
  let t_pm0 = @platform_window.monotonic_ms()
  for i in 0..<400 {
    let x = Float::from_int(i * 19 % 960 + 20)
    let y = Float::from_int(i * 13 % 680 + 10)
    let _ = engine.pointer_move(x, y)
  }
  let pm_ms = @platform_window.monotonic_ms() - t_pm0

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  println(
    "[micro] text_ellipsis (240 cells x 120 frames, ops=\{ops_count}): \{fmt_fixed(dl_ms, 2)} ms (shape_misses=\{tcs1.shaping_misses - tcs0.shaping_misses}, wrap_misses=\{tcs1.linebreak_misses - tcs0.linebreak_misses})",
  )
  println(
    "[micro] pointer_move (400 sweeps over 280 nodes): \{fmt_fixed(pm_ms, 2)} ms",
  )
}
