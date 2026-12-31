///|
fn render_store_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh_toc = ctx.is_zh_peek()
  let toc : Array[(String, String)] = [
    (
      "detached-store",
      bi(zh_toc, "独立作用域全局 Store", "Detached Global Stores"),
    ),
    (
      "plugin-pipeline",
      bi(zh_toc, "插件管线与时间旅行", "Plugins & Time-Travel"),
    ),
    (
      "live-time-travel",
      bi(zh_toc, "实时时间旅行演示", "Live Time-Travel Demo"),
    ),
    (
      "persist-adapters",
      bi(zh_toc, "零膨胀持久化适配器", "Zero-Bloat Persistence"),
    ),
  ]

  // Reactive revision + local structured log mirroring Studio's live time-travel counter store
  let tt_rev : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let action_logs : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "[store:studio_demo_counter] init -> count=\{ctx.demo_counter_value.peek()}",
    ],
  )

  let push_log = fn(entry : String) {
    let cur = action_logs.peek()
    let next : Array[String] = []
    let start = if cur.length() >= 7 { cur.length() - 6 } else { 0 }
    for i in start..<cur.length() {
      next.push(cur[i])
    }
    next.push(entry)
    action_logs.set(next)
    tt_rev.update(fn(r) { r + 1 })
  }

  let store_demo_snippet =
    #|let (tt_plugin, tt) = @ui_store.time_travel_plugin(max_snapshots=32)
    #|let log_plugin = @ui_store.logger_plugin(on_log=fn(msg) { println(msg) })
    #|let counter_def = @ui_store.define_store(
    #|  "studio_demo_counter",
    #|  plugins=[tt_plugin, log_plugin],
    #|  fn() { @ui_store.use_store_field("count", 0) },
    #|)
    #|let count = counter_def.use_store()
    #|ignore(@ui_store.store_action("studio_demo_counter", "bump", fn() {
    #|  count.update(fn(v) { v + 1 })
    #|}))
    #|ignore(tt.undo()) // hydrates previous JSON snapshot atomically
    #|ignore(tt.redo()) // steps forward to newer snapshot

  let persist_snippet =
    #|// Optional zero-bloat package: packages/ui_store_persist
    #|// Pick the exact adapter your app needs:
    #|// - preferences : lightweight OS key/value settings
    #|// - json_file   : atomic JSON file snapshots on disk
    #|// - secure      : OS Keychain / Credential Manager secrets
    #|// - sqlite      : structured transactional local database
    #|let persist = @ui_store_persist.persist_plugin(
    #|  storage=@ui_store_persist.json_file_storage("settings.json"),
    #|  paths=["theme", "locale"],
    #|)
    #|let settings_def = @ui_store.define_store(
    #|  "user_settings",
    #|  plugins=[persist],
    #|  fn() { @ui_store.use_store_field("theme", "dark") },
    #|)

  let node = bi_view(ctx, fn(zh) {
    let tt_demo = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "实时时间旅行 Store（store_action + Undo / Redo + Action Log）",
        "Live Time-Travel Store (store_action + Undo / Redo + Action Log)",
      ),
      description=bi(
        zh, "直接驱动 StudioContext 内建的 studio_demo_counter Store 与 TimeTravelController，体验快照录制、撤销、重做与分支覆盖。",
        "Drives StudioContext's live studio_demo_counter store and TimeTravelController—test tracked actions, snapshot recording, Undo/Redo, and branch overwrite.",
      ),
      code=store_demo_snippet,
      test_id="store-timetravel-demo",
      fn() {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              metric_chip(
                fn() {
                  let _ = tt_rev.get()
                  bi(zh, "当前值: ", "Count: ") +
                  "\{ctx.demo_counter_value.get()}"
                },
                accent=true,
                test_id="store-demo-value",
              ),
              metric_chip(
                fn() {
                  let _ = tt_rev.get()
                  let _ = ctx.demo_counter_value.get()
                  let snaps = ctx.demo_counter_store_tt.snapshot_count()
                  bi(zh, "快照数: ", "Snapshots: ") + "\{snaps}"
                },
                test_id="store-demo-snapshots",
              ),
              metric_chip(
                fn() {
                  let _ = tt_rev.get()
                  let _ = ctx.demo_counter_value.get()
                  let u = if ctx.demo_counter_store_tt.can_undo() {
                    bi(zh, "可撤销", "Undo: Yes")
                  } else {
                    bi(zh, "不可撤销", "Undo: No")
                  }
                  let r = if ctx.demo_counter_store_tt.can_redo() {
                    bi(zh, "可重做", "Redo: Yes")
                  } else {
                    bi(zh, "不可重做", "Redo: No")
                  }
                  u + " · " + r
                },
                test_id="store-demo-undo-state",
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                "-1",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="store-demo-dec",
                on_click=fn() {
                  ctx.bump_demo_counter(-1)
                  push_log(
                    "[store:studio_demo_counter] action bump(-1) -> count=\{ctx.demo_counter_value.peek()}",
                  )
                },
              ),
              @ui_widgets.button(
                "+1",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="store-demo-inc",
                on_click=fn() {
                  ctx.bump_demo_counter(1)
                  push_log(
                    "[store:studio_demo_counter] action bump(+1) -> count=\{ctx.demo_counter_value.peek()}",
                  )
                },
              ),
              @ui_widgets.button(
                "+5",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="store-demo-add5",
                on_click=fn() {
                  ctx.bump_demo_counter(5)
                  push_log(
                    "[store:studio_demo_counter] action bump(+5) -> count=\{ctx.demo_counter_value.peek()}",
                  )
                },
              ),
              @ui_widgets.button(
                "×2",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="store-demo-mul2",
                on_click=fn() {
                  ignore(
                    @ui_store.store_action(
                      "studio_demo_counter",
                      "multiply_x2",
                      fn() {
                        ctx.demo_counter_value.update(fn(v) {
                          if v == 0 {
                            2
                          } else {
                            v * 2
                          }
                        })
                      },
                    ),
                  )
                  push_log(
                    "[store:studio_demo_counter] action multiply_x2 -> count=\{ctx.demo_counter_value.peek()}",
                  )
                },
              ),
              @ui_widgets.button(
                bi(zh, "↶ 撤销 Undo", "↶ Undo"),
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="store-demo-undo",
                on_click=fn() {
                  if ctx.demo_counter_store_tt.undo() {
                    push_log(
                      "[time_travel] undo() -> hydrated count=\{ctx.demo_counter_value.peek()}",
                    )
                  } else {
                    push_log(
                      "[time_travel] undo() skipped (at oldest snapshot)",
                    )
                  }
                },
              ),
              @ui_widgets.button(
                bi(zh, "↷ 重做 Redo", "↷ Redo"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="store-demo-redo",
                on_click=fn() {
                  if ctx.demo_counter_store_tt.redo() {
                    push_log(
                      "[time_travel] redo() -> hydrated count=\{ctx.demo_counter_value.peek()}",
                    )
                  } else {
                    push_log(
                      "[time_travel] redo() skipped (at latest snapshot)",
                    )
                  }
                },
              ),
              @ui_widgets.button(
                bi(zh, "清空日志", "Clear Log"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="store-demo-clear-log",
                on_click=fn() {
                  action_logs.set([])
                  tt_rev.update(fn(r) { r + 1 })
                },
              ),
            ],
          ),
          // Live action log console
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad(12.0),
              @ui_dsl.gap(4.0),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                (1.0, @ui_dsl.use_theme().border_subtle)
              }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            test_id="store-demo-log-panel",
            children=[
              doc_text(
                bi(zh, "实时 Action Log", "Live Action Log"),
                size=12.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                muted=true,
              ),
              doc_text_dyn(
                fn() {
                  let entries = action_logs.get()
                  if entries.is_empty() {
                    bi(zh, "（日志已清空）", "(log cleared)")
                  } else {
                    let buf = StringBuilder()
                    for i in 0..<entries.length() {
                      if i > 0 {
                        buf.write_char('\n')
                      }
                      buf.write_string(entries[i])
                    }
                    buf.to_string()
                  }
                },
                size=12.0,
                test_id="store-demo-log-text",
              ),
            ],
          ),
        ])
      },
    )

    @chrome.page_animated_shell(test_id="doc-page-store", [
      @chrome.page_header(
        title=bi(zh, "全局 Store 与持久化", "Global Store & Persistence"),
        subtitle=bi(
          zh, "类 Pinia 的独立作用域全局状态容器、插件管线、时间旅行快照与零膨胀持久化适配器。",
          "Pinia-style detached global stores, plugin pipelines, time-travel snapshot hydration, and zero-bloat persistence adapters.",
        ),
        badge="ui_store",
        test_id="doc-store-header",
      ),
      @chrome.doc_h2(
        bi(zh, "独立作用域全局 Store", "Detached-Scope Global Stores"),
      ),
      @chrome.doc_p(
        bi(
          zh, "通过 define_store 定义的 Store 在独立的 detached ReactiveScope 中初始化，拥有 store:<id> 的 HMR 状态命名空间——即使首次访问发生在短生命周期弹窗中，关闭弹窗也不会销毁全局 Memo 或 Signal。",
          "Stores created via define_store initialize inside a detached ReactiveScope under the store:<id> HMR namespace—even if first accessed inside a short-lived modal, closing that modal never disposes the store's signals or memos.",
        ),
      ),
      @chrome.doc_kv_list([
        (
          "define_store",
          bi(
            zh, "声明单例全局 Store 并挂载可选 plugins 列表，按需懒初始化并支持 reset()。",
            "Declares a lazily initialized singleton store with optional plugins and deterministic reset().",
          ),
        ),
        (
          "use_store_field",
          bi(
            zh, "在 setup 中声明可序列化响应式字段，自动向插件上下文暴露 JSON snapshot / hydrate 桥接。",
            "Declares a reactive HMR-retained field and wires JSON snapshot/hydrate hooks for store plugins.",
          ),
        ),
        (
          "store_action",
          bi(
            zh, "以具名动作包装状态变更，触发 on_before_action / on_after_action 钩子并记录审计序列号。",
            "Wraps mutations in named actions that fire plugin hooks and record monotonic audit events.",
          ),
        ),
        (
          "logger_plugin",
          bi(
            zh, "开箱即用的结构化日志插件，自动记录 init、字段变化、action 与 reset 事件。",
            "Built-in logging plugin emitting structured init, field change, action, and reset events.",
          ),
        ),
        (
          "time_travel_plugin",
          bi(
            zh, "基于 snapshot / hydrate 的零依赖时间旅行插件，返回 TimeTravelController 实现 Undo / Redo。",
            "Zero-dependency time-travel plugin returning a TimeTravelController for atomic Undo / Redo.",
          ),
        ),
      ]),
      @chrome.doc_h2(
        bi(zh, "实时时间旅行演示", "Live Time-Travel Demo"),
      ),
      @chrome.demo_grid([tt_demo], single_col=true),
      @chrome.doc_h2(
        bi(
          zh, "零膨胀持久化（ui_store_persist）", "Zero-Bloat Persistence (ui_store_persist)",
        ),
      ),
      @chrome.doc_callout(
        title=bi(
          zh, "按需引入，不使用即 0B 体积开销", "Opt-In Zero Binary Delta When Unused",
        ),
        body=bi(
          zh, "ui_store 核心包保持纯 MoonBit 零外部 I/O 依赖；持久化能力拆分为独立可选包 ui_store_persist，通过 StorePlugin 接入，支持按字段路径白名单（paths）选择性落盘。",
          "ui_store stays 100% pure MoonBit with zero I/O dependencies. Persistence lives in the optional ui_store_persist package as a StorePlugin with optional per-field path allowlists.",
        ),
        variant=@ui_widgets.AlertVariant::Info,
      ),
      @chrome.doc_kv_list([
        (
          "preferences",
          bi(
            zh, "轻量级键值偏好存储，适合主题、语言、窗口折叠等高频配置。",
            "Lightweight key-value preferences ideal for theme, locale, and workspace toggles.",
          ),
        ),
        (
          "json_file",
          bi(
            zh, "原子写入本地 JSON 文件快照，适合文档元数据与离线草稿。",
            "Atomic local JSON file snapshots suited for workspace metadata and offline drafts.",
          ),
        ),
        (
          "secure",
          bi(
            zh, "对接系统安全凭据库（Keychain / Credential Manager），保护 Token 与密钥。",
            "Bridges OS secure storage (Keychain / Credential Manager) for tokens and credentials.",
          ),
        ),
        (
          "sqlite",
          bi(
            zh, "结构化事务型本地数据库适配器，适合大规模历史记录与离线缓存。",
            "Structured transactional SQLite adapter for high-volume histories and offline caches.",
          ),
        ),
      ]),
      @chrome.doc_code_block(
        ctx,
        persist_snippet,
        title=bi(
          zh, "MoonBit — ui_store_persist 插件接入", "MoonBit — ui_store_persist Plugin",
        ),
      ),
    ])
  })
  (node, toc)
}
