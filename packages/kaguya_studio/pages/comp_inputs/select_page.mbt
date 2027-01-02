///|
/// Dedicated showcase page for `@ui_widgets.select` & `@ui_widgets.multi_select`
/// strictly aligned with all 25 official Naive UI Select demos
/// (`D:\project\npm\naive-ui\src\select\demos\zhCN\`):
///  1. basic               9. remote-multiple     17. fallback-option
///  2. size               10. clearable           18. max-tag-count
///  3. multiple           11. scroll-event        19. add-tooltip
///  4. events             12. group               20. render-tag
///  5. filterable         13. many-options        21. focus
///  6. tag                14. custom-option       22. render-person
///  7. menu-width         15. custom-suffix       23. tag-input
///  8. remote             16. action              24. status
///                                                25. custom-field

///|
let select_many_options_cache : Ref[Array[@ui_widgets.SelectOptionEntry]?] = Ref(
  None,
)

///|
fn select_get_many_options() -> Array[@ui_widgets.SelectOptionEntry] {
  match select_many_options_cache.val {
    Some(arr) => arr
    None => {
      let arr : Array[@ui_widgets.SelectOptionEntry] = Array(capacity=42000)
      for i in 0..<42000 {
        let s = i.to_string()
        arr.push(
          @ui_widgets.SelectOptionEntry::item(
            @ui_widgets.SelectOption::new(s, s),
          ),
        )
      }
      select_many_options_cache.val = Some(arr)
      arr
    }
  }
}

///|
fn select_rubber_soul_entries(
  with_disabled~ : Bool = true,
) -> Array[@ui_widgets.SelectOptionEntry] {
  let mk = fn(
    v : String,
    l : String,
    dis : Bool,
  ) -> @ui_widgets.SelectOptionEntry {
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(v, l, disabled=with_disabled && dis),
    )
  }
  [
    mk(
      "song0", "Everybody's Got Something to Hide Except Me and My Monkey", true,
    ),
    mk("song1", "Drive My Car", false),
    mk("song2", "Norwegian Wood", false),
    mk("song3", "You Won't See", true),
    mk("song4", "Nowhere Man", false),
    mk("song5", "Think For Yourself", false),
    mk("song6", "The Word", false),
    mk("song7", "Michelle", true),
    mk("song8", "What goes on", false),
    mk("song9", "Girl", false),
    mk("song10", "I'm looking through you", false),
    mk("song11", "In My Life", false),
    mk("song12", "Wait", false),
  ]
}

///|
fn select_rubber_soul_plain_pairs() -> Array[(String, String)] {
  [
    ("song1", "Drive My Car"),
    ("song2", "Norwegian Wood"),
    ("song3", "You Won't See"),
    ("song4", "Nowhere Man"),
    ("song5", "Think For Yourself"),
    ("song6", "The Word"),
    ("song7", "Michelle"),
    ("song8", "What goes on"),
    ("song9", "Girl"),
    ("song10", "I'm looking through you"),
    ("song11", "In My Life"),
    ("song12", "Wait"),
  ]
}

///|
fn select_album_group_entries(
  highlight_song1_red~ : Bool = false,
) -> Array[@ui_widgets.SelectOptionEntry] {
  let song1_col : @ui_protocol.Color? = if highlight_song1_red {
    Some(@ui_protocol.Color::hex(0xEF4444U))
  } else {
    None
  }
  [
    @ui_widgets.SelectOptionEntry::group(
      key="Rubber Soul",
      label="Rubber Soul",
      children=[
        @ui_widgets.SelectOption::new(
          "song0",
          "Everybody's Got Something to Hide Except Me and My Monkey",
          disabled=true,
        ),
        @ui_widgets.SelectOption::new("song1", "Drive My Car", color?=song1_col),
        @ui_widgets.SelectOption::new("song2", "Norwegian Wood"),
        @ui_widgets.SelectOption::new("song3", "You Won't See", disabled=true),
        @ui_widgets.SelectOption::new("song4", "Nowhere Man"),
        @ui_widgets.SelectOption::new("song5", "Think For Yourself"),
        @ui_widgets.SelectOption::new("song6", "The Word"),
        @ui_widgets.SelectOption::new("song7", "Michelle", disabled=true),
        @ui_widgets.SelectOption::new("song8", "What goes on"),
        @ui_widgets.SelectOption::new("song9", "Girl"),
        @ui_widgets.SelectOption::new("song10", "I'm looking through you"),
        @ui_widgets.SelectOption::new("song11", "In My Life"),
        @ui_widgets.SelectOption::new("song12", "Wait"),
      ],
    ),
    @ui_widgets.SelectOptionEntry::group(
      key="Let It Be Album",
      label="Let It Be",
      children=[
        @ui_widgets.SelectOption::new("Two Of Us", "Two Of Us"),
        @ui_widgets.SelectOption::new("Dig A Pony", "Dig A Pony"),
        @ui_widgets.SelectOption::new(
          "Across The Universe", "Across The Universe",
        ),
        @ui_widgets.SelectOption::new("I Me Mine", "I Me Mine"),
        @ui_widgets.SelectOption::new("Dig It", "Dig It"),
        @ui_widgets.SelectOption::new("Let It Be", "Let It Be"),
        @ui_widgets.SelectOption::new("Maggie Mae", "Maggie Mae"),
        @ui_widgets.SelectOption::new(
          "I've Got A Feeling", "I've Got A Feeling",
        ),
        @ui_widgets.SelectOption::new("One After 909", "One After 909"),
        @ui_widgets.SelectOption::new(
          "The Long And Winding Road", "The Long And Winding Road",
        ),
        @ui_widgets.SelectOption::new("For You Blue", "For You Blue"),
        @ui_widgets.SelectOption::new("Get Back", "Get Back"),
      ],
    ),
  ]
}

///|
fn select_take_first_n_chars(s : String, n : Int32) -> String {
  let sb = StringBuilder()
  let mut k = 0
  for ch in s {
    if k >= n {
      break
    }
    sb.write_char(ch)
    k = k + 1
  }
  sb.to_string()
}

///|
fn select_to_lower_ascii(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for c in s {
    if c >= 'A' && c <= 'Z' {
      sb.write_char(Int32::unsafe_to_char(c.to_int() + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Scoped one-shot delay helper backed by `on_frame_step` + `begin_frame_timer`,
/// working deterministically in both live desktop and `HeadlessApp` tests.
fn select_use_debounced_timer() -> (Double, () -> Unit) -> Unit {
  let active : Ref[Bool] = Ref(false)
  let remaining_ms : Ref[Double] = Ref(0.0)
  let pending_cb : Ref[(() -> Unit)?] = Ref(None)
  @ui_dsl.on_frame_step(fn(dt_ms) {
    if active.val {
      remaining_ms.val = remaining_ms.val - dt_ms
      if remaining_ms.val <= 0.0 {
        active.val = false
        @ui_protocol.end_frame_timer()
        let cb = pending_cb.val
        pending_cb.val = None
        if cb is Some(f) {
          f()
        }
      }
    }
  })
  @ui_reactive.on_cleanup(fn() {
    if active.val {
      active.val = false
      pending_cb.val = None
      @ui_protocol.end_frame_timer()
    }
  })
  fn(delay_ms : Double, cb : () -> Unit) {
    pending_cb.val = Some(cb)
    remaining_ms.val = delay_ms
    if !active.val {
      active.val = true
      @ui_protocol.begin_frame_timer()
    }
  }
}

///|
/// Dedicated showcase page for `@ui_widgets.select` & `@ui_widgets.multi_select`
/// featuring all 25 official Naive UI Select demos + interactive Props Playground + API docs.
fn render_select_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let ph_default = ci_pick(zh, "请选择", "Please Select")
  let ph_song = ci_pick(zh, "选择歌曲", "Select Songs")
  let ph_search_song = ci_pick(zh, "搜索歌曲", "Search Songs")
  let songs_with_dis = select_rubber_soul_entries(with_disabled=true)
  let songs_plain = select_rubber_soul_plain_pairs()
  let grouped_entries = select_album_group_entries()
  let grouped_red_entries = select_album_group_entries(highlight_song1_red=true)

  // Interactive Props Playground (preserved with `playground-select` test_id)
  let pg_sel_val = @ui_reactive.use_signal("song1")
  let pg_sel_size = @ui_reactive.use_signal("medium")
  let pg_sel_status = @ui_reactive.use_signal("default")
  let pg_sel_clearable = @ui_reactive.use_signal(true)
  let pg_sel_filterable = @ui_reactive.use_signal(false)
  let pg_sel_tag = @ui_reactive.use_signal(false)
  let pg_sel_loading = @ui_reactive.use_signal(false)
  let pg_sel_disabled = @ui_reactive.use_signal(false)

  let select_playground = @chrome.props_playground(
    ctx,
    title=ci_pick(
      zh, "交互式属性演练场", "Interactive Props Playground",
    ),
    description=ci_pick(
      zh, "实时组合 Select 的尺寸、校验状态、可清空、可过滤、动态创建、加载态与禁用态。",
      "Live-toggle Select size, validation status, clearable, filterable, tag creation, loading, and disabled props.",
    ),
    test_id="playground-select",
    code_fn=fn() {
      let s_expr = match pg_sel_size.get() {
        "tiny" => "@ui_dsl.ControlSize::Tiny"
        "small" => "@ui_dsl.ControlSize::Small"
        "large" => "@ui_dsl.ControlSize::Large"
        _ => "@ui_dsl.ControlSize::Medium"
      }
      let st_expr = match pg_sel_status.get() {
        "warning" => "@ui_widgets.InputStatus::Warning"
        "error" => "@ui_widgets.InputStatus::Error"
        _ => "@ui_widgets.InputStatus::Default"
      }
      "@ui_widgets.select(val, options, size=\{s_expr}, status=\{st_expr}, clearable=\{pg_sel_clearable.get()}, filterable=\{pg_sel_filterable.get()}, tag=\{pg_sel_tag.get()}, loading=\{pg_sel_loading.get()}, disabled=\{pg_sel_disabled.get()})"
    },
    controls=fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.segmented_control(
              pg_sel_size,
              [
                ("tiny", "Tiny"),
                ("small", "Small"),
                ("medium", "Medium"),
                ("large", "Large"),
              ],
              test_id="playground-select-size",
            ),
            @ui_widgets.segmented_control(
              pg_sel_status,
              [
                ("default", "Default"),
                ("warning", "Warning"),
                ("error", "Error"),
              ],
              test_id="playground-select-status",
            ),
          ],
          gap=10.0,
        ),
        ci_wrap_row(
          [
            @ui_widgets.switch_toggle(
              pg_sel_clearable,
              label="clearable",
              test_id="playground-select-clearable",
            ),
            @ui_widgets.switch_toggle(
              pg_sel_filterable,
              label="filterable",
              test_id="playground-select-filterable",
            ),
            @ui_widgets.switch_toggle(
              pg_sel_tag,
              label="tag",
              test_id="playground-select-tag",
            ),
            @ui_widgets.switch_toggle(
              pg_sel_loading,
              label="loading",
              test_id="playground-select-loading",
            ),
            @ui_widgets.switch_toggle(
              pg_sel_disabled,
              label="disabled",
              test_id="playground-select-disabled",
            ),
          ],
          gap=12.0,
        ),
      ])
    },
    preview=fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_dsl.for_each(
            fn() {
              [
                (
                  pg_sel_size.get(),
                  pg_sel_status.get(),
                  pg_sel_clearable.get(),
                  pg_sel_filterable.get(),
                  pg_sel_tag.get(),
                  pg_sel_loading.get(),
                  pg_sel_disabled.get(),
                ),
              ]
            },
            key=fn(p) { "\{p.0}-\{p.1}-\{p.2}-\{p.3}-\{p.4}-\{p.5}-\{p.6}" },
            fn(p) {
              let size = match p.0 {
                "tiny" => @ui_dsl.ControlSize::Tiny
                "small" => @ui_dsl.ControlSize::Small
                "large" => @ui_dsl.ControlSize::Large
                _ => @ui_dsl.ControlSize::Medium
              }
              let status = match p.1 {
                "warning" => @ui_widgets.InputStatus::Warning
                "error" => @ui_widgets.InputStatus::Error
                _ => @ui_widgets.InputStatus::Default
              }
              @ui_widgets.select(
                pg_sel_val,
                [],
                options_fn=fn() { songs_with_dis },
                placeholder=ph_default,
                size~,
                status~,
                clearable=p.2,
                filterable=p.3 || p.4,
                tag=p.4,
                loading=p.5,
                disabled=p.6,
                width=240.0,
                test_id="playground-select-live",
              )
            },
          ),
          ci_readout_chip(
            fn() { "selected = \{pg_sel_val.get()}" },
            test_id="playground-select-readout",
          ),
        ],
      )
    },
  )

  // 1. 基础用法 (basic.demo.vue)
  let d1_val = @ui_reactive.use_signal("")
  let demo_basic = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础用法", "Basic"),
    description=ci_pick(
      zh, "选择器的基础用法，支持禁用单个选项与禁用整个选择器。",
      "Basic usage of Select with per-option disabled states and disabled select trigger.",
    ),
    code=(
      #|let value = @ui_reactive.use_signal("")
      #|@ui_widgets.select(value, [], options_fn=fn() { options }, fill_width=true)
      #|@ui_widgets.select(value, [], options_fn=fn() { options }, disabled=true, fill_width=true)
    ),
    test_id="demo-select-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d1_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-basic",
        ),
        @ui_widgets.select(
          d1_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          disabled=true,
          fill_width=true,
          test_id="sel-demo-basic-disabled",
        ),
      ])
    },
  )

  // 2. 尺寸 (size.demo.vue)
  let d2_val = @ui_reactive.use_signal("")
  let demo_size = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "尺寸", "Size"),
    description=ci_pick(
      zh, "提供 tiny、small、medium、large 四档统一高度尺寸。", "Four size tiers: Tiny, Small, Medium, and Large.",
    ),
    code=(
      #|@ui_widgets.select(val, opts, size=@ui_dsl.ControlSize::Tiny, fill_width=true)
      #|@ui_widgets.select(val, opts, size=@ui_dsl.ControlSize::Small, fill_width=true)
      #|@ui_widgets.select(val, opts, size=@ui_dsl.ControlSize::Medium, fill_width=true)
      #|@ui_widgets.select(val, opts, size=@ui_dsl.ControlSize::Large, fill_width=true)
    ),
    test_id="demo-select-size",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d2_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          size=@ui_dsl.ControlSize::Tiny,
          fill_width=true,
          test_id="sel-demo-size-tiny",
        ),
        @ui_widgets.select(
          d2_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          size=@ui_dsl.ControlSize::Small,
          fill_width=true,
          test_id="sel-demo-size-small",
        ),
        @ui_widgets.select(
          d2_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          size=@ui_dsl.ControlSize::Medium,
          fill_width=true,
          test_id="sel-demo-size-medium",
        ),
        @ui_widgets.select(
          d2_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          size=@ui_dsl.ControlSize::Large,
          fill_width=true,
          test_id="sel-demo-size-large",
        ),
      ])
    },
  )

  // 3. 多选 (multiple.demo.vue)
  let d3_val : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "song3",
  ])
  let demo_multiple = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "多选", "Multiple"),
    description=ci_pick(
      zh, "多选值模式，同时展示多选禁用态与已选中禁用项的回显。",
      "Select multiple values with removable tags and disabled multi-select state.",
    ),
    code=(
      #|let value = @ui_reactive.use_signal(["song3"])
      #|@ui_widgets.multi_select(value, [], options_fn=fn() { options }, searchable=false, max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited, fill_width=true)
      #|@ui_widgets.multi_select(value, [], options_fn=fn() { options }, disabled=true, fill_width=true)
    ),
    test_id="demo-select-multiple",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.multi_select(
          d3_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          searchable=false,
          clearable=false,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          fill_width=true,
          test_id="sel-demo-multiple",
        ),
        @ui_widgets.multi_select(
          d3_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          searchable=false,
          disabled=true,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          fill_width=true,
          test_id="sel-demo-multiple-disabled",
        ),
      ])
    },
  )

  // 4. UpdateValue 事件 (events.demo.vue)
  let d4_val = @ui_reactive.use_signal("")
  let demo_events = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "UpdateValue 事件", "UpdateValue Event"),
    description=ci_pick(
      zh, "通过 on_update_value 同时接收选中 value 与完整 SelectOption 对象。",
      "Receive both the updated value and full SelectOption metadata via on_update_value.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val,
      #|  options,
      #|  on_update_value=fn(v, opt) {
      #|    ctx.message("value: " + v)
      #|    if opt is Some(o) { ctx.message("option: " + o.label) }
      #|  },
      #|)
    ),
    test_id="demo-select-events",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d4_val,
          songs_plain,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-events",
          on_update_value=fn(v, opt) {
            ctx.message(
              "value: \"\{v}\"",
              variant=@ui_widgets.ToastVariant::Info,
            )
            match opt {
              Some(o) =>
                ctx.message(
                  "option: { label: \"\{o.label}\", value: \"\{o.value}\" }",
                  variant=@ui_widgets.ToastVariant::Info,
                )
              None => ()
            }
          },
        ),
        ci_readout_chip(
          fn() {
            let cur = d4_val.get()
            if cur.is_empty() {
              "value: null"
            } else {
              "value: \"\{cur}\""
            }
          },
          test_id="sel-demo-events-readout",
        ),
      ])
    },
  )

  // 5. 可过滤 (filterable.demo.vue)
  let d5_single = @ui_reactive.use_signal("")
  let d5_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let demo_filterable = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可过滤", "Filterable"),
    description=ci_pick(
      zh, "上吧！过滤器。支持单选与多选实时关键字筛选。", "Live substring filtering for both single and multiple select modes.",
    ),
    code=(
      #|@ui_widgets.select(single, options, filterable=true, placeholder="选择歌曲", fill_width=true)
      #|@ui_widgets.multi_select(multi, options, filterable=true, placeholder="选择歌曲", fill_width=true)
    ),
    test_id="demo-select-filterable",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d5_single,
          songs_plain,
          filterable=true,
          placeholder=ph_song,
          fill_width=true,
          test_id="sel-demo-filterable-single",
        ),
        @ui_widgets.multi_select(
          d5_multi,
          songs_plain,
          filterable=true,
          clearable=false,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_song,
          fill_width=true,
          test_id="sel-demo-filterable-multi",
        ),
      ])
    },
  )

  // 6. 动态创建选项 (tag.demo.vue)
  let d6_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let d6_single = @ui_reactive.use_signal("")
  let demo_tag = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "动态创建选项", "Create Options Dynamically (Tag)"),
    description=ci_pick(
      zh, "使用 tag & filterable 来允许在搜索框中输入并动态创建新的选项。",
      "Combine tag=true and filterable=true to create new options on the fly.",
    ),
    code=(
      #|@ui_widgets.multi_select(multi, [], options_fn=fn() { opts }, filterable=true, tag=true, fill_width=true)
      #|@ui_widgets.select(single, [], options_fn=fn() { opts }, filterable=true, tag=true, fill_width=true)
    ),
    test_id="demo-select-tag",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.multi_select(
          d6_multi,
          [],
          options_fn=fn() { songs_with_dis },
          filterable=true,
          tag=true,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-tag-multi",
        ),
        @ui_widgets.select(
          d6_single,
          [],
          options_fn=fn() { songs_with_dis },
          filterable=true,
          tag=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-tag-single",
        ),
      ])
    },
  )

  // 7. 菜单宽度 (menu-width.demo.vue)
  let d7_single = @ui_reactive.use_signal("")
  let d7_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let demo_menu_width = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "菜单宽度", "Menu Width"),
    description=ci_pick(
      zh, "设置 consistent_menu_width=false 让菜单宽度跟随超长选项内容自动延展（此时会禁用虚拟滚动）。",
      "Set consistent_menu_width=false so the popup expands beyond the trigger to fit wide options (disables virtual scroll).",
    ),
    code=(
      #|@ui_widgets.select(single, [], options_fn=fn() { options }, consistent_menu_width=false, fill_width=true)
      #|@ui_widgets.multi_select(multi, [], options_fn=fn() { options }, consistent_menu_width=false, fill_width=true)
    ),
    test_id="demo-select-menu-width",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d7_single,
          [],
          options_fn=fn() { songs_with_dis },
          consistent_menu_width=false,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-menu-width-single",
        ),
        @ui_widgets.multi_select(
          d7_multi,
          [],
          options_fn=fn() { songs_with_dis },
          consistent_menu_width=false,
          searchable=false,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-menu-width-multi",
        ),
      ])
    },
  )

  // 8. 异步加载（单选） (remote.demo.vue)
  let d8_val = @ui_reactive.use_signal("")
  let d8_loading = @ui_reactive.use_signal(false)
  let d8_opts : @ui_reactive.Signal[Array[@ui_widgets.SelectOptionEntry]] = @ui_reactive.use_signal([],
  )
  let d8_schedule = select_use_debounced_timer()
  let demo_remote = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "异步加载（单选）", "Remote Search (Single)"),
    description=ci_pick(
      zh, "开启 remote=true 后由 on_search 全权异步控制 options_fn 与 loading_signal，且已选项标签会被自动记忆。",
      "With remote=true, on_search asynchronously drives options_fn and loading_signal while memorizing selected labels.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val, [], options_fn=fn() { remote_opts.get() },
      #|  filterable=true, remote=true, clearable=true,
      #|  loading_signal=loading,
      #|  on_search=fn(q) { ... },
      #|)
    ),
    test_id="demo-select-remote",
    fn() {
      @ui_widgets.select(
        d8_val,
        [],
        options_fn=fn() { d8_opts.get() },
        filterable=true,
        remote=true,
        clearable=true,
        loading_signal=d8_loading,
        placeholder=ph_search_song,
        fill_width=true,
        test_id="sel-demo-remote",
        on_search=fn(query) {
          let q = select_to_lower_ascii(query.trim().to_owned())
          if q.is_empty() {
            d8_loading.set(false)
            d8_opts.set([])
            return
          }
          d8_loading.set(true)
          d8_schedule(550.0, fn() {
            let matched : Array[@ui_widgets.SelectOptionEntry] = []
            for pair in songs_plain {
              if select_to_lower_ascii(pair.1).contains(q) {
                matched.push(
                  @ui_widgets.SelectOptionEntry::item(
                    @ui_widgets.SelectOption::new(pair.0, pair.1),
                  ),
                )
              }
            }
            d8_opts.set(matched)
            d8_loading.set(false)
          })
        },
      )
    },
  )

  // 9. 异步加载（多选） (remote-multiple.demo.vue)
  let d9_val : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let d9_loading = @ui_reactive.use_signal(false)
  let d9_opts : @ui_reactive.Signal[Array[@ui_widgets.SelectOptionEntry]] = @ui_reactive.use_signal([],
  )
  let d9_schedule = select_use_debounced_timer()
  let demo_remote_multi = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "异步加载（多选）", "Remote Search (Multiple)"),
    description=ci_pick(
      zh, "多选异步检索示例，配合 clear_filter_after_select=false 选中后保留当前搜索词继续勾选。",
      "Async multi-select with clear_filter_after_select=false to preserve the search keyword after each selection.",
    ),
    code=(
      #|@ui_widgets.multi_select(
      #|  vals, [], options_fn=fn() { remote_opts.get() },
      #|  filterable=true, remote=true, clearable=true,
      #|  clear_filter_after_select=false, loading_signal=loading,
      #|  on_search=fn(q) { ... },
      #|)
    ),
    test_id="demo-select-remote-multiple",
    fn() {
      @ui_widgets.multi_select(
        d9_val,
        [],
        options_fn=fn() { d9_opts.get() },
        filterable=true,
        remote=true,
        clearable=true,
        clear_filter_after_select=false,
        loading_signal=d9_loading,
        max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
        placeholder=ph_search_song,
        fill_width=true,
        test_id="sel-demo-remote-multi",
        on_search=fn(query) {
          let q = select_to_lower_ascii(query.trim().to_owned())
          if q.is_empty() {
            d9_loading.set(false)
            d9_opts.set([])
            return
          }
          d9_loading.set(true)
          d9_schedule(550.0, fn() {
            let matched : Array[@ui_widgets.SelectOptionEntry] = []
            for pair in songs_plain {
              if select_to_lower_ascii(pair.1).contains(q) {
                matched.push(
                  @ui_widgets.SelectOptionEntry::item(
                    @ui_widgets.SelectOption::new(pair.0, pair.1),
                  ),
                )
              }
            }
            d9_opts.set(matched)
            d9_loading.set(false)
          })
        },
      )
    },
  )

  // 10. 可清空 (clearable.demo.vue)
  let d10_single = @ui_reactive.use_signal("")
  let d10_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let demo_clearable = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可清空", "Clearable"),
    description=ci_pick(
      zh, "注意只有选了值才能清空值；覆盖单选、多选、可过滤单选、可过滤多选四种组合。",
      "Clear button appears once a value is selected across single, multiple, and filterable combinations.",
    ),
    code=(
      #|@ui_widgets.select(single, opts, clearable=true)
      #|@ui_widgets.multi_select(multi, opts, searchable=false, clearable=true)
      #|@ui_widgets.select(single, opts, filterable=true, clearable=true)
      #|@ui_widgets.multi_select(multi, opts, filterable=true, clearable=true)
    ),
    test_id="demo-select-clearable",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d10_single,
          songs_plain,
          clearable=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-clear-1",
        ),
        @ui_widgets.multi_select(
          d10_multi,
          songs_plain,
          searchable=false,
          clearable=true,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-clear-2",
        ),
        @ui_widgets.select(
          d10_single,
          songs_plain,
          filterable=true,
          clearable=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-clear-3",
        ),
        @ui_widgets.multi_select(
          d10_multi,
          songs_plain,
          filterable=true,
          clearable=true,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-clear-4",
        ),
      ])
    },
  )

  // 11. 滚动事件 (scroll-event.demo.vue)
  let d11_val = @ui_reactive.use_signal("")
  let d11_opts : @ui_reactive.Signal[Array[@ui_widgets.SelectOptionEntry]] = @ui_reactive.use_signal(
    songs_plain.map(fn(p) {
      @ui_widgets.SelectOptionEntry::item(
        @ui_widgets.SelectOption::new(p.0, p.1),
      )
    }),
  )
  let demo_scroll = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "滚动事件", "Scroll Event"),
    description=ci_pick(
      zh, "配合 reset_menu_on_options_change=false 与 on_scroll(info) 在滚动触底时动态追加更多选项。",
      "Append options lazily when info.at_bottom fires while preserving scroll position via reset_menu_on_options_change=false.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val, [], options_fn=fn() { opts.get() },
      #|  reset_menu_on_options_change=false,
      #|  on_scroll=fn(info) { if info.at_bottom { append_more() } },
      #|)
    ),
    test_id="demo-select-scroll",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.select(
          d11_val,
          [],
          options_fn=fn() { d11_opts.get() },
          reset_menu_on_options_change=false,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-scroll",
          on_scroll=fn(info) {
            if info.at_bottom {
              let next = d11_opts.peek().copy()
              let n = next.length()
              next.push(
                @ui_widgets.SelectOptionEntry::item(
                  @ui_widgets.SelectOption::new("v1-\{n}", "v1-\{n}"),
                ),
              )
              next.push(
                @ui_widgets.SelectOptionEntry::item(
                  @ui_widgets.SelectOption::new("v2-\{n}", "v2-\{n}"),
                ),
              )
              d11_opts.set(next)
            }
          },
        ),
        ci_readout_chip(
          fn() {
            if ctx.is_zh() {
              "当前已加载选项数：\{d11_opts.get().length()}"
            } else {
              "Loaded options: \{d11_opts.get().length()}"
            }
          },
          test_id="sel-demo-scroll-readout",
        ),
      ])
    },
  )

  // 12. 选项组 (group.demo.vue)
  let d12_val = @ui_reactive.use_signal("")
  let demo_group = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "选项组", "Option Groups"),
    description=ci_pick(
      zh, "使用 SelectOptionEntry::group 将选项按专辑分组，并支持过滤时自动隐藏空分组。",
      "Group options with SelectOptionEntry::group; empty groups automatically hide while filtering.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val, [],
      #|  options_fn=fn() { [SelectOptionEntry::group(key="Rubber Soul", label="Rubber Soul", children=[...])] },
      #|  filterable=true,
      #|)
    ),
    test_id="demo-select-group",
    fn() {
      @ui_widgets.select(
        d12_val,
        [],
        options_fn=fn() { grouped_entries },
        filterable=true,
        placeholder=ph_default,
        fill_width=true,
        test_id="sel-demo-group",
      )
    },
  )

  // 13. 许多选项 (many-options.demo.vue)
  let d13_single = @ui_reactive.use_signal("")
  let d13_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let many_42k = select_get_many_options()
  let demo_many = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "许多选项 (42,000)", "Many Options (42,000)"),
    description=ci_pick(
      zh, "1000 倍宇宙的终极答案个数的选项（42,000 项），内置 virtual_list_dynamic O(viewport) 虚拟滚动流畅渲染。",
      "42,000 options powered by built-in virtual scrolling in O(viewport) nodes.",
    ),
    code=(
      #|// 42,000 items rendered smoothly via virtual_scroll=true
      #|@ui_widgets.select(single, [], options_fn=fn() { many_42k }, virtual_scroll=true)
      #|@ui_widgets.multi_select(multi, [], options_fn=fn() { many_42k }, virtual_scroll=true)
    ),
    test_id="demo-select-many-options",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d13_single,
          [],
          options_fn=fn() { many_42k },
          virtual_scroll=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-many-single",
        ),
        @ui_widgets.multi_select(
          d13_multi,
          [],
          options_fn=fn() { many_42k },
          searchable=false,
          virtual_scroll=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-many-multi",
        ),
      ])
    },
  )

  // 14. 自定义选项渲染 (custom-option.demo.vue)
  let d14_val = @ui_reactive.use_signal("")
  let demo_custom_option = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义选项渲染", "Custom Option Rendering"),
    description=ci_pick(
      zh, "通过 render_label 与 render_group_label 定制分组标题、前置音符图标与单选项颜色样式。",
      "Customize group titles, leading icons, and per-option colors via render_label & render_group_label.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val, [], options_fn=fn() { grouped_entries },
      #|  render_group_label=fn(_k, lbl) { @ui_dsl.text(lbl + "(Cool!)") },
      #|  render_label=fn(opt, _sel) { row([text("♪"), text(opt.label)]) },
      #|)
    ),
    test_id="demo-select-custom-option",
    fn() {
      @ui_widgets.select(
        d14_val,
        [],
        options_fn=fn() { grouped_red_entries },
        placeholder=ph_default,
        fill_width=true,
        test_id="sel-demo-custom-option",
        render_group_label=fn(_key, lbl) {
          ci_text(
            "\{lbl}(Cool!)",
            size=11.5,
            weight=@ui_protocol.FontWeight::SemiBold,
            tone=CiTone::Accent,
          )
        },
        render_label=fn(opt, _sel) {
          let t0 = @ui_dsl.use_theme_peek()
          let fg = match opt.color {
            Some(c) if !opt.disabled => c
            _ => if opt.disabled { t0.text_muted } else { t0.text_primary }
          }
          @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
            @ui_dsl.text("♪", size=13.0, color=fg),
            @ui_dsl.text(
              opt.label,
              size=13.5,
              color=fg,
              overflow=@ui_protocol.TextOverflow::Ellipsis,
            ),
          ])
        },
      )
    },
  )

  // 15. 自定义箭头 (custom-suffix.demo.vue)
  let d15_v1 = @ui_reactive.use_signal("")
  let d15_v2 = @ui_reactive.use_signal("")
  let d15_show1 = @ui_reactive.use_signal(false)
  let d15_show2 = @ui_reactive.use_signal(false)
  let demo_custom_suffix = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义箭头", "Custom Arrow Suffix"),
    description=ci_pick(
      zh, "整点不一样的：利用受控 show 与 render_arrow 在展开时切换闪电图标或搜索放大镜。",
      "Customize suffix icon dynamically with controlled show + render_arrow.",
    ),
    code=(
      #|@ui_widgets.select(v1, opts, show=show1, render_arrow=fn(open) { text(if open { "⚡✓" } else { "⚡" }) })
      #|@ui_widgets.select(v2, opts, show=show2, filterable=true, render_arrow=fn(open) { text(if open { "⌕" } else { "▾" }) })
    ),
    test_id="demo-select-custom-suffix",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d15_v1,
          songs_plain,
          show=d15_show1,
          placeholder=ph_song,
          fill_width=true,
          test_id="sel-demo-suffix-1",
          render_arrow=fn(is_open) {
            ci_text(
              if is_open {
                "⚡✓"
              } else {
                "⚡"
              },
              size=13.0,
              tone=if is_open { CiTone::Accent } else { CiTone::Muted },
            )
          },
        ),
        @ui_widgets.select(
          d15_v2,
          songs_plain,
          show=d15_show2,
          filterable=true,
          placeholder=ph_song,
          fill_width=true,
          test_id="sel-demo-suffix-2",
          render_arrow=fn(is_open) {
            ci_text(
              if is_open {
                "⌕"
              } else {
                "▾"
              },
              size=13.0,
              tone=if is_open { CiTone::Accent } else { CiTone::Muted },
            )
          },
        ),
      ])
    },
  )

  // 16. 操作插槽 (action.demo.vue)
  let d16_val = @ui_reactive.use_signal("")
  let d16_short_opts : Array[@ui_widgets.SelectOptionEntry] = [
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "song0",
        "Everybody's Got Something to Hide Except Me and My Monkey",
        disabled=true,
      ),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new("song1", "Drive My Car"),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new("song2", "Norwegian Wood"),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new("song3", "You Won't See", disabled=true),
    ),
  ]
  let demo_action = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "操作插槽", "Header & Action Slots"),
    description=ci_pick(
      zh, "通过 header 与 action 插槽在下拉菜单顶部和底部嵌入提示或快捷操作。",
      "Embed custom header and footer action regions inside the dropdown menu.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val, [], options_fn=fn() { opts },
      #|  header=fn() { @ui_dsl.text("不知道放些什么") },
      #|  action=fn() { @ui_dsl.text("如果你点开了这个例子，你可能需要它") },
      #|)
    ),
    test_id="demo-select-action",
    fn() {
      @ui_widgets.select(
        d16_val,
        [],
        options_fn=fn() { d16_short_opts },
        placeholder=ph_default,
        fill_width=true,
        test_id="sel-demo-action",
        header=fn() {
          ci_text(
            ci_pick(zh, "不知道放些什么", "Not sure what to put here"),
            size=12.5,
            tone=CiTone::Secondary,
          )
        },
        action=fn() {
          ci_text(
            ci_pick(
              zh, "如果你点开了这个例子，你可能需要它", "If you opened this demo, you may need an action slot",
            ),
            size=12.5,
            tone=CiTone::Accent,
          )
        },
      )
    },
  )

  // 17. 回退选项 (fallback-option.demo.vue)
  let d17_single = @ui_reactive.use_signal(
    ci_pick(zh, "一个不知哪里来的值", "An unknown value"),
  )
  let d17_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    ci_pick(zh, "一个不知哪里来的值", "First unknown value"),
    ci_pick(zh, "两个不知哪里来的值", "Second unknown value"),
  ])
  let demo_fallback = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "回退选项", "Fallback Option"),
    description=ci_pick(
      zh, "默认按原值回退显示，可传入 Custom 自定义裁剪回退标签，或设为 Disabled 隐藏并清除不在选项中的非法值。",
      "Fallback behavior for unknown values: Default echo, Custom label transform, or Disabled to hide and sanitize invalid values.",
    ),
    code=(
      #|@ui_widgets.select(single, opts) // Default fallback
      #|@ui_widgets.multi_select(multi, opts, fallback_option=Custom(trim))
      #|@ui_widgets.select(single, opts, placeholder="无回退选项", fallback_option=Disabled)
      #|@ui_widgets.multi_select(multi, opts, placeholder="无回退选项", fallback_option=Disabled)
    ),
    test_id="demo-select-fallback",
    fn() {
      let ph_no_fb = ci_pick(zh, "无回退选项", "No Fallback Option")
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d17_single,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-fb-default",
        ),
        @ui_widgets.multi_select(
          d17_multi,
          [],
          options_fn=fn() { songs_with_dis },
          searchable=false,
          fallback_option=@ui_widgets.SelectFallbackMode::Custom(fn(v) {
            @ui_widgets.SelectOption::new(v, select_take_first_n_chars(v, 2))
          }),
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-fb-custom",
        ),
        @ui_widgets.select(
          d17_single,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder=ph_no_fb,
          fallback_option=@ui_widgets.SelectFallbackMode::Disabled,
          fill_width=true,
          test_id="sel-demo-fb-disabled-single",
        ),
        @ui_widgets.multi_select(
          d17_multi,
          [],
          options_fn=fn() { songs_with_dis },
          searchable=false,
          placeholder=ph_no_fb,
          fallback_option=@ui_widgets.SelectFallbackMode::Disabled,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          fill_width=true,
          test_id="sel-demo-fb-disabled-multi",
        ),
      ])
    },
  )

  // 18. 最大标签数量 (max-tag-count.demo.vue)
  let d18_val : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "song1", "song2", "song4", "song5",
  ])
  let demo_max_tag = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "最大标签数量", "Max Tag Count"),
    description=ci_pick(
      zh, "设定固定数量 Fixed(3) 或单行响应式 Responsive，悬浮 +N 徽章可弹出预览全部省略标签。",
      "Cap visible tags to Fixed(3) or single-line Responsive; hover the +N pill to preview hidden tags.",
    ),
    code=(
      #|@ui_widgets.multi_select(val, opts, max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Responsive, size=@ui_dsl.ControlSize::Small)
      #|@ui_widgets.multi_select(val, opts, max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Fixed(3))
    ),
    test_id="demo-select-max-tag",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.multi_select(
          d18_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder="maxTagCount = responsive",
          searchable=false,
          size=@ui_dsl.ControlSize::Small,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Responsive,
          fill_width=true,
          test_id="sel-demo-max-tag-responsive",
        ),
        @ui_widgets.multi_select(
          d18_val,
          [],
          options_fn=fn() { songs_with_dis },
          placeholder="maxTagCount = 3",
          searchable=false,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Fixed(3),
          fill_width=true,
          test_id="sel-demo-max-tag-3",
        ),
      ])
    },
  )

  // 19. 给选项增加 Tooltip (add-tooltip.demo.vue)
  let d19_val = @ui_reactive.use_signal("")
  let demo_tooltip = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "给选项增加 Tooltip", "Add Tooltip to Options"),
    description=ci_pick(
      zh, "render_option_wrapper 可以包裹整个选项节点，轻松为每一项附加悬浮 Tooltip。",
      "Use render_option_wrapper to wrap every menu option row inside a Tooltip.",
    ),
    code=(
      #|@ui_widgets.select(
      #|  val, [], options_fn=fn() { opts },
      #|  render_option_wrapper=fn(node, opt, _sel) {
      #|    @ui_widgets.tooltip("Rubber Soul - " + opt.label, node, placement=@ui_base.FloatingPlacement::Right)
      #|  },
      #|)
    ),
    test_id="demo-select-tooltip",
    fn() {
      @ui_widgets.select(
        d19_val,
        [],
        options_fn=fn() { songs_with_dis },
        placeholder=ph_default,
        fill_width=true,
        test_id="sel-demo-tooltip",
        render_option_wrapper=fn(node, opt, _sel) {
          @ui_widgets.tooltip(
            "Rubber Soul - \{opt.label}",
            node,
            placement=@ui_base.FloatingPlacement::Right,
          )
        },
      )
    },
  )

  // 20. 自定义标签渲染 (render-tag.demo.vue)
  let d20_val : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "value1", "value2",
  ])
  let d20_opts : Array[@ui_widgets.SelectOptionEntry] = [
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "value1",
        ci_pick(zh, "今天在摸鱼", "Chilling Today"),
        tag="success",
      ),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "value2",
        ci_pick(zh, "工作没做完", "Work Unfinished"),
        tag="warning",
      ),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "value3",
        ci_pick(zh, "晚上要加班", "Overtime Tonight"),
        tag="error",
      ),
    ),
  ]
  let demo_render_tag = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义标签渲染", "Custom Tag Rendering"),
    description=ci_pick(
      zh, "给标签一点颜色看看：通过 render_tag 返回语义彩色可关闭 Tag。",
      "Render semantic colored closable tags via render_tag.",
    ),
    code=(
      #|@ui_widgets.multi_select(
      #|  val, [], options_fn=fn() { mood_opts },
      #|  render_tag=fn(opt, handle_close) {
      #|    @ui_widgets.tag(opt.label, variant=..., size=@ui_dsl.ControlSize::Small, closable=true, on_close=handle_close)
      #|  },
      #|)
    ),
    test_id="demo-select-render-tag",
    fn() {
      @ui_widgets.multi_select(
        d20_val,
        [],
        options_fn=fn() { d20_opts },
        searchable=false,
        max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
        placeholder=ph_default,
        fill_width=true,
        test_id="sel-demo-render-tag",
        render_tag=fn(opt, handle_close) {
          let variant = match opt.tag {
            "success" => @ui_widgets.TagVariant::Success
            "warning" => @ui_widgets.TagVariant::Warning
            "error" => @ui_widgets.TagVariant::Danger
            _ => @ui_widgets.TagVariant::Default
          }
          @ui_widgets.tag(
            opt.label,
            variant~,
            size=@ui_dsl.ControlSize::Small,
            closable=true,
            on_close=handle_close,
          )
        },
      )
    },
  )

  // 21. 手动 focus & blur (focus.demo.vue)
  let d21_val = @ui_reactive.use_signal("")
  let d21_ctrl = @ui_widgets.SelectController::new()
  let d21_state = @ui_reactive.use_signal("idle")
  let d21_schedule = select_use_debounced_timer()
  let demo_focus = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "手动 focus & blur", "Manual Focus & Blur"),
    description=ci_pick(
      zh, "通过 SelectController 命令式调用 focus() 与 blur()（点击按钮聚焦，1 秒后自动失焦）。",
      "Imperatively call focus() and blur() via SelectController (focuses for 1 second then blurs).",
    ),
    code=(
      #|let ctrl = @ui_widgets.SelectController::new()
      #|@ui_widgets.button("聚焦，一秒后失效", on_click=fn() { ctrl.focus(); schedule(1000.0, fn() { ctrl.blur() }) })
      #|@ui_widgets.select(val, opts, controller=ctrl)
    ),
    test_id="demo-select-focus",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              ci_pick(zh, "聚焦，一秒后失效", "Focus, blur in 1s"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sel-demo-focus-btn",
              on_click=fn() {
                d21_ctrl.focus()
                d21_schedule(1000.0, fn() { d21_ctrl.blur() })
              },
            ),
            @ui_widgets.select(
              d21_val,
              songs_plain,
              controller=d21_ctrl,
              placeholder=ph_default,
              width=200.0,
              test_id="sel-demo-focus-select",
              on_focus=fn() { d21_state.set("focused") },
              on_blur=fn() { d21_state.set("blurred") },
            ),
          ],
        ),
        ci_readout_chip(
          fn() { "focus state = \{d21_state.get()}" },
          test_id="sel-demo-focus-readout",
        ),
      ])
    },
  )

  // 22. 选择人员 (render-person.demo.vue)
  let d22_s1 = @ui_reactive.use_signal("07akioni")
  let d22_s2 = @ui_reactive.use_signal("")
  let d22_m1 : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "07akioni",
  ])
  let d22_m2 : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let person_opts : Array[@ui_widgets.SelectOptionEntry] = [
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "07akioni",
        "07akioni",
        description="Core Maintainer",
        color=@ui_protocol.Color::hex(0x18A058U),
      ),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "08akioni",
        "08akioni",
        description="Design Systems",
        color=@ui_protocol.Color::hex(0x2080F0U),
      ),
    ),
    @ui_widgets.SelectOptionEntry::item(
      @ui_widgets.SelectOption::new(
        "09akioni",
        "09akioni",
        description="Graphics Engine",
        color=@ui_protocol.Color::hex(0xF0A020U),
      ),
    ),
  ]
  let render_person_label = fn(
    opt : @ui_widgets.SelectOption,
    _sel : Bool,
  ) -> @ui_dsl.Node {
    @ui_dsl.row(
      gap=10.0,
      padding=@ui_protocol.Edge::symmetric(vertical=2.0, horizontal=0.0),
      align=@ui_protocol.Align::Center,
      children=[
        @ui_widgets.avatar(
          opt.label,
          size=28.0,
          round=true,
          bg_color?=opt.color,
        ),
        @ui_dsl.column(gap=1.0, children=[
          ci_text(opt.label, size=13.5, weight=@ui_protocol.FontWeight::Medium),
          ci_text(
            if opt.description.is_empty() {
              "description"
            } else {
              opt.description
            },
            size=11.5,
            tone=CiTone::Muted,
          ),
        ]),
      ],
    )
  }
  let render_person_single_tag = fn(
    opt : @ui_widgets.SelectOption,
    _close : () -> Unit,
  ) -> @ui_dsl.Node {
    @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
      @ui_widgets.avatar(opt.label, size=22.0, round=true, bg_color?=opt.color),
      ci_text(opt.label, size=13.5),
    ])
  }
  let render_person_multi_tag = fn(
    opt : @ui_widgets.SelectOption,
    handle_close : () -> Unit,
  ) -> @ui_dsl.Node {
    @ui_widgets.tag(
      opt.label,
      round=true,
      size=@ui_dsl.ControlSize::Small,
      closable=true,
      icon=fn() {
        @ui_widgets.avatar(
          opt.label,
          size=18.0,
          round=true,
          bg_color?=opt.color,
        )
      },
      on_close=handle_close,
    )
  }
  let demo_person = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "选择人员", "Select People (Avatar)"),
    description=ci_pick(
      zh, "结合 render_label 与 render_tag 将 Select 定制为带头像和简介的人员选择器（覆盖单选/多选与可过滤）。",
      "Turn Select into a rich people picker with Avatar + subtitle options and custom single/multi tags.",
    ),
    code=(
      #|@ui_widgets.select(val, [], options_fn=fn() { people }, render_label=render_person_label, render_tag=render_person_single_tag)
      #|@ui_widgets.multi_select(vals, [], options_fn=fn() { people }, render_label=render_person_label, render_tag=render_person_multi_tag, filterable=true)
    ),
    test_id="demo-select-person",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d22_s1,
          [],
          options_fn=fn() { person_opts },
          render_label=render_person_label,
          render_tag=render_person_single_tag,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-person-1",
        ),
        @ui_widgets.select(
          d22_s2,
          [],
          options_fn=fn() { person_opts },
          render_label=render_person_label,
          render_tag=render_person_single_tag,
          filterable=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-person-2",
        ),
        @ui_widgets.multi_select(
          d22_m1,
          [],
          options_fn=fn() { person_opts },
          render_label=render_person_label,
          render_tag=render_person_multi_tag,
          searchable=false,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-person-3",
        ),
        @ui_widgets.multi_select(
          d22_m2,
          [],
          options_fn=fn() { person_opts },
          render_label=render_person_label,
          render_tag=render_person_multi_tag,
          filterable=true,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-person-4",
        ),
      ])
    },
  )

  // 23. 作为 Tag 框输入使用 (tag-input.demo.vue)
  let d23_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let demo_tag_input = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "作为 Tag 框输入使用", "Use as Tag Input"),
    description=ci_pick(
      zh, "使用 tag=true、show_menu=false 和 show_arrow=false 来作为纯 Tag 框输入使用，输入后按回车确认，按退格删除末尾标签。",
      "Combine tag=true, show_menu=false, and show_arrow=false for an inline tag-input bar (Enter to add, Backspace to delete).",
    ),
    code=(
      #|@ui_widgets.multi_select(
      #|  tags, [],
      #|  filterable=true, tag=true,
      #|  show_arrow=false, show_menu=false,
      #|  placeholder="输入，按回车确认",
      #|)
    ),
    test_id="demo-select-tag-input",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.multi_select(
          d23_tags,
          [],
          filterable=true,
          tag=true,
          show_arrow=false,
          show_menu=false,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ci_pick(
            zh, "输入，按回车确认", "Type and press Enter",
          ),
          fill_width=true,
          test_id="sel-demo-tag-input",
        ),
        ci_readout_chip(
          fn() { "tags = [\{ci_join_strings(d23_tags.get(), ", ")}]" },
          test_id="sel-demo-tag-input-readout",
        ),
      ])
    },
  )

  // 24. 验证状态 (status.demo.vue)
  let d24_warn = @ui_reactive.use_signal("")
  let d24_err = @ui_reactive.use_signal("")
  let demo_status = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "验证状态", "Validation Status"),
    description=ci_pick(
      zh, "输入的验证状态可以脱离表单独立使用，支持 Warning 与 Error 边框及聚焦光环。",
      "Standalone Warning and Error validation states usable outside a form.",
    ),
    code=(
      #|@ui_widgets.select(warn, opts, status=@ui_widgets.InputStatus::Warning, placeholder="")
      #|@ui_widgets.select(err, opts, status=@ui_widgets.InputStatus::Error, placeholder="")
    ),
    test_id="demo-select-status",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d24_warn,
          songs_plain,
          status=@ui_widgets.InputStatus::Warning,
          placeholder="",
          fill_width=true,
          test_id="sel-demo-status-warning",
        ),
        @ui_widgets.select(
          d24_err,
          songs_plain,
          status=@ui_widgets.InputStatus::Error,
          placeholder="",
          fill_width=true,
          test_id="sel-demo-status-error",
        ),
      ])
    },
  )

  // 25. 自定义字段 (custom-field.demo.vue)
  let d25_single = @ui_reactive.use_signal("")
  let d25_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let raw_custom_nodes : Array[@ui_widgets.SelectRawNode] = [
    @ui_widgets.SelectRawNode::group(
      key="Rubber Soul",
      Map([("whateverLabel", "Rubber Soul")]),
      children_field="whateverChildren",
      children=[
        @ui_widgets.SelectRawNode::option(
          Map([
            (
              "whateverLabel", "Everybody's Got Something to Hide Except Me and My Monkey",
            ),
            ("whateverValue", "song0"),
          ]),
          disabled=true,
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "Drive My Car"), ("whateverValue", "song1")]),
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "Norwegian Wood"), ("whateverValue", "song2")]),
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "You Won't See"), ("whateverValue", "song3")]),
          disabled=true,
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "Nowhere Man"), ("whateverValue", "song4")]),
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "In My Life"), ("whateverValue", "song11")]),
        ),
      ],
    ),
    @ui_widgets.SelectRawNode::group(
      key="Let It Be Album",
      Map([("whateverLabel", "Let It Be")]),
      children_field="whateverChildren",
      children=[
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "Two Of Us"), ("whateverValue", "Two Of Us")]),
        ),
        @ui_widgets.SelectRawNode::option(
          Map([
            ("whateverLabel", "Across The Universe"),
            ("whateverValue", "Across The Universe"),
          ]),
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "Let It Be"), ("whateverValue", "Let It Be")]),
        ),
        @ui_widgets.SelectRawNode::option(
          Map([("whateverLabel", "Get Back"), ("whateverValue", "Get Back")]),
        ),
      ],
    ),
  ]
  let custom_field_entries = @ui_widgets.select_entries_from_raw(
    raw_custom_nodes,
    label_field="whateverLabel",
    value_field="whateverValue",
    children_field="whateverChildren",
  )
  let demo_custom_field = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义字段", "Custom Fields"),
    description=ci_pick(
      zh, "后端会传来各种各样的数据：用 SelectRawNode 与 select_entries_from_raw 映射自定义 label_field / value_field / children_field。",
      "Map backend payloads with arbitrary field names via SelectRawNode & select_entries_from_raw.",
    ),
    code=(
      #|let entries = @ui_widgets.select_entries_from_raw(
      #|  raw_nodes,
      #|  label_field="whateverLabel",
      #|  value_field="whateverValue",
      #|  children_field="whateverChildren",
      #|)
      #|@ui_widgets.select(single, [], options_fn=fn() { entries }, filterable=true)
      #|@ui_widgets.multi_select(multi, [], options_fn=fn() { entries }, filterable=true)
    ),
    test_id="demo-select-custom-field",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.select(
          d25_single,
          [],
          options_fn=fn() { custom_field_entries },
          filterable=true,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-custom-field-single",
        ),
        @ui_widgets.multi_select(
          d25_multi,
          [],
          options_fn=fn() { custom_field_entries },
          filterable=true,
          max_tag_count_mode=@ui_widgets.SelectMaxTagCount::Unlimited,
          placeholder=ph_default,
          fill_width=true,
          test_id="sel-demo-custom-field-multi",
        ),
      ])
    },
  )

  let api_props = @chrome.api_table(ctx, title="Select & Multi-Select Props", [
    (
      "selected",
      "Signal[String] / Signal[Array[String]]",
      "-",
      ci_pick(zh, "受控选中值信号", "Controlled selected value signal"),
    ),
    (
      "options / options_fn",
      "Array[(String, String)] / () -> Array[SelectOptionEntry]",
      "[] / None",
      ci_pick(
        zh, "静态键值对或响应式选项/分组条目列表", "Static (value, label) pairs or reactive SelectOptionEntry list",
      ),
    ),
    (
      "size / menu_size",
      "ControlSize?",
      "Medium",
      ci_pick(
        zh, "触发器与下拉菜单尺寸 (Tiny / Small / Medium / Large)", "Trigger and dropdown menu size tiers",
      ),
    ),
    (
      "status",
      "InputStatus?",
      "Default",
      ci_pick(zh, "独立验证状态 (Warning / Error)", "Validation status"),
    ),
    (
      "clearable / clear_created_options_on_clear",
      "Bool",
      "false / true",
      ci_pick(
        zh, "是否可清空以及清空时是否同步清除 tag 创建的选项",
        "Show clear button and whether to clear tag-created options",
      ),
    ),
    (
      "filterable / filter / clear_filter_after_select",
      "Bool / (String, SelectOption) -> Bool / Bool",
      "false / default / true",
      ci_pick(
        zh, "本地搜索过滤、自定义过滤函数与多选后是否清空搜索词",
        "Local filtering, custom matcher, and clearing filter after select",
      ),
    ),
    (
      "remote / loading / loading_signal",
      "Bool / Bool / Signal[Bool]?",
      "false",
      ci_pick(
        zh, "异步远程检索模式（自动记忆已选项）与加载状态",
        "Remote async mode with memorized options and loading indicator",
      ),
    ),
    (
      "tag / on_create / show_menu",
      "Bool / (String) -> SelectOption / Bool",
      "false / default / true",
      ci_pick(
        zh, "动态创建选项；show_menu=false 时切换为纯 Tag 输入框",
        "Dynamic tag creation; show_menu=false enables inline tag input",
      ),
    ),
    (
      "consistent_menu_width / virtual_scroll",
      "Bool",
      "true / true",
      ci_pick(
        zh, "菜单是否与触发器等宽；>40 项时自动启用 O(viewport) 虚拟滚动",
        "Match trigger width; virtual scroll automatically activates for >40 items",
      ),
    ),
    (
      "max_tag_count_mode",
      "SelectMaxTagCount",
      "Fixed(3)",
      ci_pick(
        zh, "多选标签上限：Unlimited / Fixed(n) / Responsive（单行自适应 + Hover 预览）",
        "Multi-select tag limit: Unlimited, Fixed(n), or single-line Responsive with hover preview",
      ),
    ),
    (
      "fallback_option",
      "SelectFallbackMode",
      "Default",
      ci_pick(
        zh, "未知值的回退策略：Default / Disabled / Custom(fn)", "Unknown-value fallback: Default, Disabled, or Custom(fn)",
      ),
    ),
    (
      "render_label / render_group_label / render_option_wrapper / render_tag / render_arrow",
      "Custom Render Callbacks",
      "None",
      ci_pick(
        zh, "自定义选项标签、分组标题、整行包裹器（如 Tooltip）、标签与后缀箭头",
        "Custom option label, group header, row wrapper (e.g. Tooltip), tag, and arrow renderers",
      ),
    ),
    (
      "header / action / empty",
      "(() -> Node)?",
      "None",
      ci_pick(
        zh, "菜单顶部、底部操作区与空态插槽", "Menu header, footer action, and empty state slots",
      ),
    ),
    (
      "on_update_value / on_search / on_scroll / on_clear / on_focus / on_blur / on_update_show",
      "Event Callbacks",
      "None",
      ci_pick(
        zh, "完整事件回调体系（含触底滚动信息 SelectScrollInfo）",
        "Full lifecycle and interaction callbacks including SelectScrollInfo",
      ),
    ),
    (
      "controller",
      "SelectController?",
      "None",
      ci_pick(
        zh, "命令式实例方法：focus / blur / focus_input / blur_input / open / close",
        "Imperative methods: focus, blur, focus_input, blur_input, open, close",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "选择器 Select", "Select"),
        subtitle=ci_pick(
          zh, "选点啥！完整对标 Naive UI Select 设计的 25 个交互演示：单选、多选、分组、42,000 项虚拟滚动、异步检索、动态建标、自定义字段与渲染器。",
          "Select something! 25 interactive demos aligned with Naive UI Select: single, multiple, groups, 42k virtual scroll, remote search, tag creation, custom fields & renderers.",
        ),
        badge="ui_widgets",
        test_id="page-header-select",
      ),
      select_playground,
      @chrome.demo_grid([
        demo_basic, demo_size, demo_multiple, demo_events, demo_filterable, demo_tag,
        demo_menu_width, demo_remote, demo_remote_multi, demo_clearable, demo_scroll,
        demo_group, demo_many, demo_custom_option, demo_custom_suffix, demo_action,
        demo_fallback, demo_max_tag, demo_tooltip, demo_render_tag, demo_focus, demo_person,
        demo_tag_input, demo_status, demo_custom_field,
      ]),
      api_props,
    ],
    test_id="page-comp-select",
  )

  let toc : Array[(String, String)] = [
    ("playground", ci_pick(zh, "属性演练场", "Playground")),
    ("basic", ci_pick(zh, "基础用法", "Basic")),
    ("size", ci_pick(zh, "尺寸", "Size")),
    ("multiple", ci_pick(zh, "多选", "Multiple")),
    ("events", ci_pick(zh, "UpdateValue 事件", "UpdateValue Event")),
    ("filterable", ci_pick(zh, "可过滤", "Filterable")),
    ("tag", ci_pick(zh, "动态创建选项", "Create Options")),
    ("menu-width", ci_pick(zh, "菜单宽度", "Menu Width")),
    ("remote", ci_pick(zh, "异步加载（单选）", "Remote (Single)")),
    (
      "remote-multiple",
      ci_pick(zh, "异步加载（多选）", "Remote (Multiple)"),
    ),
    ("clearable", ci_pick(zh, "可清空", "Clearable")),
    ("scroll-event", ci_pick(zh, "滚动事件", "Scroll Event")),
    ("group", ci_pick(zh, "选项组", "Option Groups")),
    ("many-options", ci_pick(zh, "许多选项 (42k)", "Many Options (42k)")),
    ("custom-option", ci_pick(zh, "自定义选项渲染", "Custom Option")),
    ("custom-suffix", ci_pick(zh, "自定义箭头", "Custom Arrow")),
    ("action", ci_pick(zh, "操作插槽", "Action Slots")),
    ("fallback-option", ci_pick(zh, "回退选项", "Fallback Option")),
    ("max-tag-count", ci_pick(zh, "最大标签数量", "Max Tag Count")),
    ("add-tooltip", ci_pick(zh, "选项 Tooltip", "Option Tooltip")),
    ("render-tag", ci_pick(zh, "自定义标签渲染", "Custom Tags")),
    ("focus", ci_pick(zh, "手动 focus & blur", "Focus & Blur")),
    ("render-person", ci_pick(zh, "选择人员", "Select People")),
    ("tag-input", ci_pick(zh, "Tag 框输入", "Tag Input")),
    ("status", ci_pick(zh, "验证状态", "Validation Status")),
    ("custom-field", ci_pick(zh, "自定义字段", "Custom Fields")),
    ("api", "API"),
  ]
  (page, toc)
}
