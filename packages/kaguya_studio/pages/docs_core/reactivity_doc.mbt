///|
#derive(Eq)
priv struct ReactiveTask {
  id : String
  title : String
  hits : Int32
}

///|
fn render_reactivity_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh_toc = ctx.is_zh_peek()
  let toc : Array[(String, String)] = [
    ("run-once", bi(zh_toc, "Run-once 组件模型", "Run-Once Model")),
    ("primitives", bi(zh_toc, "核心响应式原语", "Reactive Primitives")),
    ("live-demos", bi(zh_toc, "实时交互演示", "Live Interactive Demos")),
    ("best-practices", bi(zh_toc, "最佳实践代码", "Idiomatic Patterns")),
  ]

  // Demo A state: Signal + Memo + Effect + batch coalescing (hoisted across locale switches)
  let count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let multiplier : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(2)
  let product = @ui_reactive.use_memo(fn() { count.get() * multiplier.get() })
  let effect_runs : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let last_action : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "mount",
  )
  let _ = @ui_reactive.use_effect(fn() {
    let _ = count.get()
    let _ = multiplier.get()
    effect_runs.set(effect_runs.peek() + 1)
  })

  // Demo B state: KeyedStore + for_each with stable business keys
  let task_store : @ui_reactive.KeyedStore[String, ReactiveTask] = @ui_reactive.KeyedStore::new(
    key=fn(t) { t.id },
    initial=[
      { id: "k-layout", title: "Layout Engine", hits: 1, },
      { id: "k-signal", title: "Signal Graph", hits: 2, },
      { id: "k-motion", title: "120Hz Springs", hits: 1, },
    ],
  )
  let next_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(4)
  let last_reconcile : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "init (3 items)",
  )

  let snapshot_tasks = fn() -> Array[ReactiveTask] {
    let out : Array[ReactiveTask] = []
    for k in task_store.keys_peek() {
      if task_store.get_signal(k) is Some(sig) {
        out.push(sig.peek())
      }
    }
    out
  }

  let apply_reconcile = fn(next : Array[ReactiveTask]) {
    let st = task_store.reconcile(next)
    let reord = if st.reordered { "true" } else { "false" }
    last_reconcile.set(
      "added=\{st.added} updated=\{st.updated} unchanged=\{st.unchanged} removed=\{st.removed} reordered=\{reord}",
    )
  }

  let batch_snippet =
    #|let count = @ui_reactive.use_signal(1)
    #|let mult = @ui_reactive.use_signal(2)
    #|let product = @ui_reactive.use_memo(fn() { count.get() * mult.get() })
    #|let _ = @ui_reactive.use_effect(fn() {
    #|  // Coalesces multiple writes inside batch(...) into 1 execution
    #|  ignore(count.get() + mult.get())
    #|})
    #|@ui_reactive.batch(fn() {
    #|  count.update(fn(v) { v + 1 })
    #|  count.update(fn(v) { v + 1 })
    #|  count.update(fn(v) { v + 1 })
    #|  mult.update(fn(m) { if m >= 4 { 1 } else { m + 1 } })
    #|})

  let keyed_snippet =
    #|let store = @ui_reactive.KeyedStore::new(key=fn(t) { t.id }, initial=items)
    #|// Reconciling only notifies the specific item Signal that changed!
    #|let stats = store.reconcile(next_items)
    #|@ui_dsl.for_each(
    #|  fn() { store.items() },
    #|  key=fn(pair) { pair.0 },
    #|  fn(pair) {
    #|    @ui_dsl.text_dyn(fn() { "\{pair.1.get().title} (#\{pair.1.get().hits})" })
    #|  },
    #|)

  let idiom_snippet =
    #|// NEVER read sig.get() bare at top level of a component!
    #|// GOOD: wrap reads inside reactive sinks or use peek() / untracked(...)
    #|let theme_bg = @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface })
    #|let saved_count = @ui_reactive.use_state("slot_count", 0) // survives Dev HMR
    #|let one_time = saved_count.peek() // intentional non-reactive snapshot

  let node = bi_view(ctx, fn(zh) {
    let demo_batch = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "Signal + Memo + Effect 与 batch 事务合并", "Signal + Memo + Effect & batch() Coalescing",
      ),
      description=bi(
        zh, "对比单步 +1 与 batch(+3 & 倍率变化)：batch 内部 4 次 Signal 写入仅触发 1 次 Effect 执行。",
        "Compare single +1 vs batch(+3 & mult): 4 signal writes inside batch() coalesce into exactly 1 Effect execution.",
      ),
      code=batch_snippet,
      test_id="react-batch-demo",
      fn() {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              metric_chip(
                fn() { "count = \{count.get()}" },
                accent=true,
                test_id="react-count-val",
              ),
              metric_chip(
                fn() { "mult = \{multiplier.get()}x" },
                test_id="react-mult-val",
              ),
              metric_chip(
                fn() { "memo = \{product.get()}" },
                test_id="react-memo-val",
              ),
              metric_chip(
                fn() {
                  bi(zh, "Effect 执行: ", "Effect runs: ") +
                  "\{effect_runs.get()}"
                },
                accent=true,
                test_id="react-effect-runs",
              ),
            ],
          ),
          doc_text_dyn(
            fn() {
              bi(zh, "最近操作: ", "Last action: ") + last_action.get()
            },
            size=12.0,
            muted=true,
            test_id="react-last-action",
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                "+1",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="react-inc-one",
                on_click=fn() {
                  last_action.set("+1 (1 write -> +1 effect)")
                  count.update(fn(v) { v + 1 })
                },
              ),
              @ui_widgets.button(
                "batch(+3)",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="react-batch-three",
                on_click=fn() {
                  last_action.set("batch(+3 & mult) (4 writes -> +1 effect!)")
                  @ui_reactive.batch(fn() {
                    count.update(fn(v) { v + 1 })
                    count.update(fn(v) { v + 1 })
                    count.update(fn(v) { v + 1 })
                    multiplier.update(fn(m) { if m >= 4 { 1 } else { m + 1 } })
                  })
                },
              ),
              @ui_widgets.button(
                "untracked peek",
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="react-untracked-btn",
                on_click=fn() {
                  let snap = @ui_reactive.untracked(fn() {
                    "count=\{count.peek()}, memo=\{product.peek()}"
                  })
                  last_action.set("untracked -> \{snap} (0 effects)")
                },
              ),
              @ui_widgets.button(
                bi(zh, "重置", "Reset"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="react-batch-reset",
                on_click=fn() {
                  last_action.set("reset (batched)")
                  @ui_reactive.batch(fn() {
                    count.set(1)
                    multiplier.set(2)
                  })
                },
              ),
            ],
          ),
        ])
      },
    )

    let demo_keyed = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "KeyedStore + for_each 稳定业务主键列表", "KeyedStore + for_each Stable Business Keys",
      ),
      description=bi(
        zh, "按业务 ID 进行 O(delta) 就地对账：未变化的条目零通知，重排仅更新顺序信号。",
        "O(delta) in-place reconciliation by business ID: unchanged items emit zero notifications and reordering updates only the order signal.",
      ),
      code=keyed_snippet,
      test_id="react-keyed-demo",
      fn() {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                bi(zh, "新增条目", "Add Item"),
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="react-keyed-add",
                on_click=fn() {
                  let seq = next_seq.peek()
                  next_seq.set(seq + 1)
                  let cur = snapshot_tasks()
                  cur.push({
                    id: "k-item-\{seq}",
                    title: "Module #\{seq}",
                    hits: 1,
                  })
                  apply_reconcile(cur)
                },
              ),
              @ui_widgets.button(
                bi(zh, "逆序重排", "Shuffle / Reverse"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="react-keyed-shuffle",
                on_click=fn() {
                  let cur = snapshot_tasks()
                  let rev : Array[ReactiveTask] = []
                  let mut i = cur.length() - 1
                  while i >= 0 {
                    rev.push(cur[i])
                    i -= 1
                  }
                  apply_reconcile(rev)
                },
              ),
              @ui_widgets.button(
                bi(zh, "更新首项", "Update First"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="react-keyed-bump",
                on_click=fn() {
                  let cur = snapshot_tasks()
                  if cur.length() > 0 {
                    let first = cur[0]
                    cur[0] = { ..first, hits: first.hits + 1, }
                    apply_reconcile(cur)
                  }
                },
              ),
              @ui_widgets.button(
                bi(zh, "清空", "Clear"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="react-keyed-clear",
                on_click=fn() { apply_reconcile([]) },
              ),
            ],
          ),
          metric_chip(
            fn() { last_reconcile.get() },
            test_id="react-keyed-stats",
          ),
          @ui_dsl.show(
            fn() { task_store.keys().length() == 0 },
            fallback=fn() {
              @ui_dsl.for_each(
                fn() { task_store.items() },
                key=fn(pair) { pair.0 },
                gap=6.0,
                test_id="react-keyed-list",
                fn(pair) {
                  let item_key = pair.0
                  let item_sig = pair.1
                  @ui_dsl.row(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.w_fill(),
                      @ui_dsl.pad_xy(10.0, 8.0),
                      @ui_dsl.gap(8.0),
                      @ui_dsl.align(@ui_protocol.Align::Center),
                      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                      @ui_dsl.bg_dyn(fn() {
                        @ui_dsl.use_theme().bg_surface_secondary
                      }),
                      @ui_dsl.border_dyn(fn() {
                        (1.0, @ui_dsl.use_theme().border_subtle)
                      }),
                      @ui_dsl.animate(@ui_dsl.theme_transition()),
                    ]),
                    children=[
                      @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
                        doc_text(
                          item_key,
                          size=11.5,
                          weight=@ui_protocol.FontWeight::SemiBold,
                          accent=true,
                        ),
                        doc_text_dyn(
                          fn() { item_sig.get().title },
                          size=13.0,
                          weight=@ui_protocol.FontWeight::Medium,
                        ),
                      ]),
                      doc_text_dyn(
                        fn() { "hits: \{item_sig.get().hits}" },
                        size=12.0,
                        muted=true,
                      ),
                    ],
                  )
                },
              )
            },
            fn() {
              doc_text(
                bi(
                  zh, "列表为空，点击「新增条目」添加带业务主键的记录。",
                  "List is empty. Click Add Item to reconcile new keyed entries.",
                ),
                size=12.5,
                muted=true,
                test_id="react-keyed-empty",
              )
            },
          ),
        ])
      },
    )

    @chrome.page_animated_shell(test_id="doc-page-reactivity", [
      @chrome.page_header(
        title=bi(zh, "响应式系统", "Fine-Grained Reactivity"),
        subtitle=bi(
          zh, "Run-once 组件执行模型、Signal / Memo / Effect 依赖图、batch 事务合并、HMR 状态槽位与 KeyedStore 对账。",
          "Run-once components, Signal / Memo / Effect dependency graph, batch() coalescing, HMR-retained use_state slots, and KeyedStore reconciliation.",
        ),
        badge="Signal Graph",
        test_id="doc-reactivity-header",
      ),
      @chrome.doc_h2(
        bi(zh, "Run-once 组件模型", "Run-Once Component Model"),
      ),
      @chrome.doc_p(
        bi(
          zh, "与传统虚拟 DOM 框架不同，Kaguya 的组件函数只在挂载时执行一次，用于搭建静态节点树并建立 Signal 到单个属性或文本节点的精准订阅链路。",
          "Unlike Virtual DOM frameworks, Kaguya component functions execute exactly once on mount to assemble the node tree and wire fine-grained reactive subscriptions directly to individual text nodes, styles, and conditional slots.",
        ),
      ),
      @chrome.doc_callout(
        title=bi(
          zh, "禁止在组件顶层裸读 sig.get()", "Never Read sig.get() Bare at Component Top Level",
        ),
        body=bi(
          zh, "顶层裸读会触发 ReactiveDiagnostic::UntrackedRead 告警且后续变化不会自动刷新 UI。请始终将动态读取包裹在 text_dyn / show / for_each / bg_dyn 中，一次性读取请使用 sig.peek() 或 untracked(...)。",
          "A top-level sig.get() triggers ReactiveDiagnostic::UntrackedRead and never re-updates the UI. Always wrap dynamic reads inside text_dyn, show, for_each, or Style::of([bg_dyn(...)]); use sig.peek() or untracked(...) for intentional one-time reads.",
        ),
        variant=@ui_widgets.AlertVariant::Warning,
      ),
      @chrome.doc_h2(
        bi(zh, "核心响应式原语", "Core Reactive Primitives"),
      ),
      @chrome.doc_kv_list([
        (
          "Signal[T] / use_signal",
          bi(
            zh, "可读写细粒度响应式单元；支持 get() 订阅、peek() 无追踪读取、set() 相等性剪枝与 update()。",
            "Writable fine-grained reactive cell with tracked get(), untracked peek(), equality-checked set(), and update().",
          ),
        ),
        (
          "use_memo",
          bi(
            zh, "懒求值且带值相等剪枝的派生信号，仅在上游依赖变化且结果改变时通知下游。",
            "Lazily evaluated derived Memo[T] with equality memoization so downstream effects only fire on real value changes.",
          ),
        ),
        (
          "use_effect",
          bi(
            zh, "自动追踪依赖并在当前 ReactiveScope 销毁时自动清理副作用。",
            "Automatically tracks signal dependencies and disposes cleanly with its owning ReactiveScope.",
          ),
        ),
        (
          "batch / untracked",
          bi(
            zh, "batch 将多次 Signal 写入合并为单次刷新波次；untracked 在读取时临时抑制依赖收集。",
            "batch() coalesces multiple writes into a single flush wave; untracked() reads signals without subscribing.",
          ),
        ),
        (
          "use_state (HMR)",
          bi(
            zh, "基于 JSON 编解码与组件实例路径持久化状态槽位，在 Dev mbt-v8 热重载期间完整保留用户输入。",
            "JSON-backed state slot keyed by component instance path so user state survives Dev mbt-v8 HMR swaps.",
          ),
        ),
        (
          "KeyedStore[K, T]",
          bi(
            zh, "按业务主键维护每项独立 Signal，配合 for_each 与 reconcile 实现 O(delta) 列表更新。",
            "Maintains per-item Signals indexed by business key for O(delta) reconciliation with for_each.",
          ),
        ),
      ]),
      @chrome.doc_h2(bi(zh, "实时交互演示", "Live Interactive Demos")),
      @chrome.demo_grid([demo_batch, demo_keyed]),
      @chrome.doc_h2(bi(zh, "最佳实践代码", "Idiomatic Patterns")),
      @chrome.doc_code_block(
        ctx,
        idiom_snippet,
        title=bi(
          zh, "MoonBit — 规范订阅与 HMR 状态槽位", "MoonBit — Tracked Sinks & HMR Slots",
        ),
      ),
    ])
  })
  (node, toc)
}
