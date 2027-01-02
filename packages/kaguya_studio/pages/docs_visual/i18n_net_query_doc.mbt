///|
fn create_demo_i18n_catalog() -> @ui_i18n.I18nCatalog {
  let cat = @ui_i18n.I18nCatalog::new(locale="zh-CN", fallback_locale="en-US")
  cat.add_messages(
    "zh-CN",
    Map([
      (
        "greeting", "你好，{name}！欢迎体验 Kaguya 细粒度国际化。",
      ),
      (
        "summary", "当前工作区有 {count} 项待同步任务，切换语言时零组件卸载。",
      ),
      ("cta", "向 {name} 发送 {count} 条通知"),
    ]),
  )
  cat.add_messages(
    "en-US",
    Map([
      ("greeting", "Hello, {name}! Welcome to fine-grained Kaguya i18n."),
      (
        "summary", "You have {count} queued tasks — zero remounts when switching locale.",
      ),
      ("cta", "Notify {name} ({count} items)"),
    ]),
  )
  cat.add_messages(
    "ja-JP",
    Map([
      (
        "greeting", "こんにちは、{name}さん！Kaguya の細粒度 i18n へようこそ。",
      ),
      (
        "summary", "同期待ちのタスクは {count} 件です。言語切替時に再マウントしません。",
      ),
      ("cta", "{name} に {count} 件の通知を送る"),
    ]),
  )
  cat
}

///|
fn i18n_live_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let catalog = create_demo_i18n_catalog()
  let loc_sig = @ui_reactive.use_signal("zh-CN")
  let user_name = @ui_reactive.use_signal("Kaguya")
  let task_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(3)
  let missing = catalog.find_missing_keys(reference_locale="en-US")
  let code =
    #|let i18n = @ui_i18n.I18nCatalog::new(locale="zh-CN", fallback_locale="en-US")
    #|i18n.add_messages("zh-CN", {
    #|  "greeting": "你好，{name}！",
    #|  "summary": "共有 {count} 项待同步任务。",
    #|})
    #|@ui_dsl.text_dyn(fn() {
    #|  i18n.t("summary", params={ "count": "\{count.get()}" })
    #|})
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "实时多语言词典与参数插值演示"
    } else {
      "Live Multi-Locale I18nCatalog & Parameter Interpolation"
    },
    description=if is_zh {
      "在独立的本地 I18nCatalog 中实时切换 zh-CN / en-US / ja-JP，并修改 {name} 与 {count} 参数，仅触发对应文本节点细粒度更新。"
    } else {
      "Switch a local I18nCatalog across zh-CN, en-US, and ja-JP while editing {name} and {count} interpolation parameters without remounting."
    },
    code~,
    test_id="doc-i18n-live",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_widgets.segmented_control(
              loc_sig,
              [
                ("zh-CN", "中文 zh-CN"),
                ("en-US", "English en-US"),
                ("ja-JP", "日本語 ja-JP"),
              ],
              test_id="doc-i18n-locale-seg",
              on_change=fn(loc) { catalog.set_locale(loc) },
            ),
            @ui_widgets.badge(
              if is_zh {
                "缺键检测：\{missing.length()} 项缺失"
              } else {
                "Missing keys: \{missing.length()}"
              },
              variant=if missing.length() == 0 {
                @ui_widgets.BadgeVariant::Success
              } else {
                @ui_widgets.BadgeVariant::Warning
              },
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
              vdoc_text(
                "{name}:",
                size=12.5,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.text_secondary },
              ),
              @ui_widgets.text_input(
                user_name,
                placeholder="Kaguya",
                width=@ui_protocol.Size::Px(150.0),
                test_id="doc-i18n-name-input",
              ),
            ]),
            @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
              vdoc_text(
                "{count}:",
                size=12.5,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.text_secondary },
              ),
              @ui_widgets.button(
                "-1",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="doc-i18n-dec",
                on_click=fn() {
                  task_count.update(fn(c) { if c > 0 { c - 1 } else { 0 } })
                },
              ),
              vdoc_text_dyn(
                fn() { "\{task_count.get()}" },
                size=13.5,
                weight=@ui_protocol.FontWeight::Bold,
                color_fn=fn(t) { t.accent_primary },
                test_id="doc-i18n-count-val",
              ),
              @ui_widgets.button(
                "+1",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="doc-i18n-inc",
                on_click=fn() { task_count.update(fn(c) { c + 1 }) },
              ),
            ]),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(14.0),
            @ui_dsl.gap(8.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="doc-i18n-output-card",
          children=[
            vdoc_text_dyn(
              fn() {
                let raw_name = user_name.get()
                let name = if raw_name.is_empty() { "Kaguya" } else { raw_name }
                catalog.t("greeting", params=Map([("name", name)]))
              },
              size=14.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.text_primary },
              test_id="doc-i18n-greeting",
            ),
            vdoc_text_dyn(
              fn() {
                catalog.t(
                  "summary",
                  params=Map([("count", "\{task_count.get()}")]),
                )
              },
              size=13.0,
              color_fn=fn(t) { t.text_secondary },
              test_id="doc-i18n-summary",
            ),
            vdoc_text_dyn(
              fn() {
                let raw_name = user_name.get()
                let name = if raw_name.is_empty() { "Kaguya" } else { raw_name }
                let loc = catalog.current_locale()
                let msg = catalog.t(
                  "cta",
                  params=Map([("name", name), ("count", "\{task_count.get()}")]),
                )
                "[\{loc}] \{msg}"
              },
              size=12.0,
              weight=@ui_protocol.FontWeight::Medium,
              color_fn=fn(t) { t.accent_primary },
            ),
          ],
        ),
      ])
    },
  )
}

///|
fn query_boundary_live_demo(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let client = @ui_query.QueryClient::new()
  let endpoint = @ui_reactive.use_signal("packages")
  let fail_mode = @ui_reactive.use_signal(false)
  let fetch_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let last_source = @ui_reactive.use_signal("init")
  let query = @ui_query.use_query(
    key=fn() { "studio/\{endpoint.get()}" },
    client~,
    tables=["studio"],
    fetcher=fn(key, finish) {
      let next_n = fetch_count.peek() + 1
      fetch_count.set(next_n)
      if fail_mode.peek() {
        last_source.set("error (#\{next_n})")
        finish(Err("Simulated 503 for \{key}"))
      } else {
        last_source.set("fetched (#\{next_n})")
        let payload = if key.contains("users") {
          "3 active collaborators · cached under key \{key}"
        } else if key.contains("releases") {
          "kaguya v0.22.0-rc1 · native AOT verified (\{key})"
        } else {
          "18 workspace packages · dual-target clean (\{key})"
        }
        finish(Ok(payload))
      }
    },
  )
  let code =
    #|let client = @ui_query.QueryClient::new()
    #|let query = @ui_query.use_query(
    #|  key=fn() { "studio/\{endpoint.get()}" },
    #|  client~,
    #|  tables=["studio"],
    #|  fetcher=fn(key, finish) { finish(Ok("Payload for \{key}")) },
    #|)
    #|@ui_dsl.resource_boundary(
    #|  loading=fn() { @ui_widgets.spinner(label="Loading...") },
    #|  error=fn(msg, retry) { @ui_widgets.alert(msg, variant=Danger) },
    #|  fn() { ... },
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "实时 ui_query + resource_boundary 沙盒"
    } else {
      "Live ui_query + resource_boundary Sandbox"
    },
    description=if is_zh {
      "切换资源键触发真实 QueryClient 请求与缓存失效，开启模拟错误体验 resource_boundary 错误态与一键重试。"
    } else {
      "Switch query keys to exercise live QueryClient fetching and table invalidation, or toggle simulated errors to test resource_boundary recovery."
    },
    code~,
    test_id="doc-query-boundary-demo",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.segmented_control(
              endpoint,
              [
                ("packages", "packages"),
                ("users", "users"),
                ("releases", "releases"),
              ],
              test_id="doc-query-endpoint-seg",
            ),
            @ui_widgets.switch_toggle(
              fail_mode,
              label=if is_zh { "模拟失败" } else { "Simulate Error" },
              test_id="doc-query-fail-switch",
            ),
            @ui_widgets.button(
              if is_zh {
                "表级失效并刷新"
              } else {
                "Invalidate & Refetch"
              },
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="doc-query-invalidate-btn",
              on_click=fn() { client.invalidate("studio") },
            ),
          ],
        ),
        @ui_dsl.resource_boundary(
          test_id="doc-query-resource-boundary",
          loading=fn() {
            @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
              @ui_widgets.spinner(
                size=@ui_widgets.SpinnerSize::Sm,
                label="Loading query...",
              ),
              vdoc_text_dyn(
                fn() {
                  if is_zh {
                    "正在拉取数据..."
                  } else {
                    "Fetching query..."
                  }
                },
                size=13.0,
                color_fn=fn(t) { t.text_secondary },
              ),
            ])
          },
          error=fn(msg, retry) {
            @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
              @ui_widgets.alert(
                if is_zh {
                  "查询失败"
                } else {
                  "Query Failed"
                },
                description=msg,
                variant=@ui_widgets.AlertVariant::Danger,
                test_id="doc-query-error-alert",
              ),
              @ui_widgets.button(
                if is_zh {
                  "恢复并重试"
                } else {
                  "Recover & Retry"
                },
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="doc-query-retry-btn",
                on_click=fn() {
                  fail_mode.set(false)
                  retry()
                },
              ),
            ])
          },
          fn() {
            @ui_dsl.register_boundary_resource(
              fn() {
                match query.status.get() {
                  @ui_query.QueryStatus::Loading =>
                    @ui_dsl.ResourceStatus::Loading
                  @ui_query.QueryStatus::Error(err) =>
                    @ui_dsl.ResourceStatus::Failed(err)
                  _ => @ui_dsl.ResourceStatus::Ready
                }
              },
              retry=fn() { query.refetch() },
            )
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad(12.0),
                @ui_dsl.gap(6.0),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              test_id="doc-query-result-card",
              children=[
                vdoc_text_dyn(
                  fn() {
                    match query.data.get() {
                      Some(v) => v
                      None => "Idle"
                    }
                  },
                  size=13.5,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color_fn=fn(t) { t.text_primary },
                  test_id="doc-query-data-text",
                ),
                vdoc_text_dyn(
                  fn() {
                    "Fetch count: \{fetch_count.get()} · Status: \{last_source.get()}"
                  },
                  size=12.0,
                  color_fn=fn(t) { t.text_secondary },
                  test_id="doc-query-meta-text",
                ),
              ],
            )
          },
        ),
      ])
    },
  )
}

///|
fn render_i18n_net_query_doc_body(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let net_query_code =
    #|// 1. Async HTTP / Streaming / WebSocket via ui_net
    #|let client = @ui_net.NetClient::new()
    #|let resp = client.fetch(@ui_net.HttpRequest::get("https://api.example.com/todos"))
    #|let stream = client.fetch_stream(@ui_net.HttpRequest::get("https://api.example.com/events"))
    #|let ws = client.connect_ws("wss://api.example.com/live")
    #|
    #|// 2. SWR Cache & Table Invalidation via ui_query
    #|let todos = @ui_query.use_query(
    #|  key="todos",
    #|  tags=["todos"],
    #|  stale_time_ms=30_000,
    #|  fn() { fetch_todos(client) },
    #|)
    #|let add_todo = @ui_query.use_mutation(
    #|  invalidates=["todos"],
    #|  fn(title : String) { post_todo(client, title) },
    #|)
  let storage_code =
    #|// 3. Cross-platform persistence via ui_storage
    #|let prefs = @ui_storage.Preferences::open("my_app")
    #|prefs.set_string("locale", "zh-CN")
    #|
    #|// OS Keychain for secrets (Credential Manager / Keychain / libsecret)
    #|@ui_storage.keychain_set("my_app", "api_token", token)
    #|
    #|// Embedded SQLite with reactive table invalidation
    #|let db = @ui_storage.SqliteDb::open("app.db")
    #|db.exec("CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, body TEXT)")
  @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh {
          "国际化 / 网络 / Query 与存储"
        } else {
          "i18n, Networking, Query & Storage"
        },
        subtitle=if is_zh {
          "零重建响应式 I18nCatalog、异步 HTTP/SSE/WebSocket（ui_net）、SWR 数据缓存（ui_query）与本地持久化（ui_storage）。"
        } else {
          "Zero-remount I18nCatalog, async HTTP/SSE/WebSocket (ui_net), SWR query caching (ui_query), and local persistence (ui_storage)."
        },
        badge="Data",
        test_id="doc-i18n-net-query-header",
      ),
      @chrome.doc_h2(
        if is_zh {
          "细粒度国际化（ui_i18n）"
        } else {
          "Fine-Grained Internationalization (ui_i18n)"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "I18nCatalog 内部持有响应式 locale : Signal[String]。当文本通过 text_dyn(fn() { i18n.t(...) }) 或 i18n.t_node(...) 订阅翻译键时，切换语言只会精准更新文案节点本身，不会卸载表单状态或打断动画，并内置缺失键静态审计 find_missing_keys。"
        } else {
          "I18nCatalog stores a reactive locale : Signal[String]. Binding copy via text_dyn(fn() { i18n.t(...) }) or i18n.t_node(...) updates only text nodes when the locale changes, preserving local component state and animations, while find_missing_keys audits translation coverage."
        },
      ),
      i18n_live_demo(ctx, is_zh),
      @chrome.doc_h2(
        if is_zh {
          "网络请求与数据查询（ui_net + ui_query）"
        } else {
          "Networking & SWR Data Query (ui_net + ui_query)"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "Kaguya 遵循单线程 MoonBit GC 不变式：ui_net 在后台原生工作线程执行 HTTP/SSE/WebSocket I/O，并将原始字节块通过安全队列投递回 UI 线程唤醒。ui_query 在此之上提供请求去重、Stale-While-Revalidate 缓存、基于标签的表级失效，以及与 @ui_dsl.resource_boundary 无缝衔接的加载/错误边界。"
        } else {
          "Following the single-threaded MoonBit GC invariant, ui_net executes HTTP/SSE/WebSocket I/O on native worker threads and dispatches raw bytes back to the UI thread. ui_query layers request deduplication, SWR caching, tag-based invalidation, and @ui_dsl.resource_boundary integration on top."
        },
      ),
      query_boundary_live_demo(ctx, is_zh),
      @chrome.doc_code_block(
        ctx,
        net_query_code,
        title=if is_zh {
          "ui_net + ui_query 协同示例"
        } else {
          "ui_net + ui_query Integration"
        },
      ),
      @chrome.doc_h2(
        if is_zh {
          "本地持久化栈（ui_storage）"
        } else {
          "Local Persistence Stack (ui_storage)"
        },
      ),
      @chrome.doc_kv_list([
        (
          "ui_i18n::I18nCatalog",
          if is_zh {
            "多语言词典、fallback_locale 回退、{param} 插值与 find_missing_keys 一致性检查"
          } else {
            "Multi-locale dictionary with fallback_locale, {param} interpolation, and missing-key audits"
          },
        ),
        (
          "ui_net::NetClient",
          if is_zh {
            "支持 fetch（REST/JSON）、fetch_stream（SSE/AI 流式响应）与 connect_ws（全双工 WebSocket）及 Mock 测试后端"
          } else {
            "fetch (REST/JSON), fetch_stream (SSE/LLM streaming), connect_ws (WebSocket), and deterministic mock transport"
          },
        ),
        (
          "ui_query::use_query / use_mutation",
          if is_zh {
            "自动缓存与请求合并，变更成功后按标签（table tags）触发相关查询静默刷新"
          } else {
            "Deduplicated SWR cache where mutations trigger automatic tag/table invalidation"
          },
        ),
        (
          "ui_storage::Preferences",
          if is_zh {
            "轻量键值配置存储，适合主题偏好、窗口尺寸与最近打开目录"
          } else {
            "Lightweight key-value preferences for theme choice, window geometry, and MRU lists"
          },
        ),
        (
          "ui_storage::Keychain",
          if is_zh {
            "调用系统安全凭据库（Windows Credential Manager / macOS Keychain / Linux libsecret）保存敏感 Token"
          } else {
            "OS-backed secure credential storage (Windows Credential Manager / macOS Keychain / libsecret)"
          },
        ),
        (
          "ui_storage::SQLite",
          if is_zh {
            "嵌入式关系型数据库，支持离线优先桌面应用并与 ui_query 表级失效联动"
          } else {
            "Embedded relational database for offline-first desktop apps paired with query invalidation"
          },
        ),
      ]),
      @chrome.doc_code_block(
        ctx,
        storage_code,
        title=if is_zh {
          "ui_storage（Preferences / Keychain / SQLite）"
        } else {
          "ui_storage (Preferences / Keychain / SQLite)"
        },
      ),
      @chrome.doc_h2(
        if is_zh {
          "数据流架构总览"
        } else {
          "Data Flow Architecture"
        },
      ),
      @chrome.api_table(
        ctx,
        title=if is_zh {
          "生态数据层职责划分"
        } else {
          "Ecosystem Data Layer Responsibilities"
        },
        [
          (
            "ui_i18n",
            "I18nCatalog",
            "fallback_locale",
            if is_zh {
              "细粒度语言切换、参数插值与缺键审计"
            } else {
              "Fine-grained locale switching, interpolation, and missing-key audits"
            },
          ),
          (
            "ui_net",
            "NetClient / WS / SSE",
            "Mockable",
            if is_zh {
              "跨平台非阻塞网络传输，严格隔离原生线程与 MoonBit 堆"
            } else {
              "Cross-platform async transport isolating native worker threads from MoonBit GC"
            },
          ),
          (
            "ui_query",
            "use_query / use_mutation",
            "SWR Cache",
            if is_zh {
              "服务端状态缓存、并发去重、失败重试与表级失效"
            } else {
              "Server-state cache, deduplication, retry, and tag-based invalidation"
            },
          ),
          (
            "ui_storage",
            "Preferences / Keychain / SQLite",
            "Local",
            if is_zh {
              "配置、加密凭据与结构化关系型本地持久化"
            } else {
              "Local persistence across preferences, OS keychain, and embedded SQLite"
            },
          ),
        ],
      ),
    ],
    test_id="doc-i18n-net-query-page",
  )
}

///|
fn render_i18n_net_query_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh = ctx.is_zh_peek()
  let toc = if is_zh {
    [
      ("i18n", "细粒度国际化演示"),
      ("net-query", "ui_net 与 ui_query"),
      ("storage", "ui_storage 本地持久化"),
      ("api", "数据层职责表"),
    ]
  } else {
    [
      ("i18n", "Fine-Grained i18n Demo"),
      ("net-query", "ui_net & ui_query"),
      ("storage", "ui_storage Persistence"),
      ("api", "Data Layer Table"),
    ]
  }
  (vdoc_bilingual_page(ctx, render_i18n_net_query_doc_body), toc)
}
