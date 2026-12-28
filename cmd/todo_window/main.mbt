///|
#derive(Eq)
priv enum TodoFilter {
  All
  Active
  Done
}

///|
priv struct TodoEntry {
  id : Int32
  title : String
  done : @kaguya.Signal[Bool]
}

///|
impl Eq for TodoEntry with fn equal(self, other) {
  self.id == other.id && self.title == other.title
}

///|
/// Interactive pure MoonBit TodoList desktop UI showcasing fine-grained reactivity,
/// Flexbox layout, native Windows anti-aliased Chinese/English vector fonts,
/// text input (click + Chinese IME / ASCII + Backspace + Enter), and filtering.
fn desktop_todo_app() -> @kaguya.Node {
  let draft = @kaguya.use_signal("")
  let filter = @kaguya.use_signal(TodoFilter::All)
  let next_id = @kaguya.use_signal(4)
  let items : @kaguya.Signal[Array[TodoEntry]] = @kaguya.use_signal([
    {
      id: 1,
      title: "接入 Windows / Linux 原生抗锯齿中英文字体",
      done: @kaguya.use_signal(true),
    },
    {
      id: 2,
      title: "点击左侧 [ ] 切换完成状态，或点击 X 删除",
      done: @kaguya.use_signal(false),
    },
    {
      id: 3,
      title: "点击上方输入框，试试中文输入法 + 回车添加",
      done: @kaguya.use_signal(false),
    },
  ])

  let remaining_count = @kaguya.use_memo(fn() {
    let mut left = 0
    for item in items.get() {
      if !item.done.get() {
        left = left + 1
      }
    }
    left
  })

  let visible_items = fn() -> Array[TodoEntry] {
    let f = filter.get()
    let out : Array[TodoEntry] = []
    for item in items.get() {
      let is_done = item.done.get()
      let keep = match f {
        All => true
        Active => !is_done
        Done => is_done
      }
      if keep {
        out.push(item)
      }
    }
    out
  }

  let add_todo = fn() {
    let title = draft.peek()
    if title.length() == 0 {
      return
    }
    let id = next_id.peek()
    next_id.set(id + 1)
    let copy = items.peek().copy()
    copy.push({ id, title, done: @kaguya.use_signal(false), })
    items.set(copy)
    draft.set("")
  }

  let remove_todo = fn(target_id : Int32) {
    let next : Array[TodoEntry] = []
    for item in items.peek() {
      if item.id != target_id {
        next.push(item)
      }
    }
    items.set(next)
  }

  let clear_done = fn() {
    let next : Array[TodoEntry] = []
    for item in items.peek() {
      if !item.done.peek() {
        next.push(item)
      }
    }
    items.set(next)
  }

  let filter_tab = fn(label : String, target : TodoFilter) -> @kaguya.Node {
    @kaguya.show(
      fn() { filter.get() == target },
      fallback=fn() {
        @kaguya.button(label, variant=@kaguya.ButtonVariant::Secondary, on_click=fn() {
          filter.set(target)
        })
      },
      fn() {
        @kaguya.button(label, variant=@kaguya.ButtonVariant::Primary, on_click=fn() {
          filter.set(target)
        })
      },
    )
  }

  @kaguya.column(
    width=@kaguya.Size::Fill,
    height=@kaguya.Size::Fill,
    padding=@kaguya.Edge::all(20.0),
    bg=Some(@kaguya.Color::hex(0xEEF2F6U)),
    children=[
      @kaguya.column(
        gap=16.0,
        padding=@kaguya.Edge::all(22.0),
        width=@kaguya.Size::Fill,
        bg=Some(@kaguya.Color::hex(0xFFFFFFU)),
        radius=14.0,
        border_width=Some(1.0),
        border_color=Some(@kaguya.Color::hex(0xCBD5E1U)),
        children=[
          // Header bar: Title + remaining tasks badge
          @kaguya.row(
            width=@kaguya.Size::Fill,
            align=@kaguya.Align::Center,
            justify=@kaguya.Justify::SpaceBetween,
            children=[
              @kaguya.column(gap=4.0, children=[
                @kaguya.text(
                  "Kaguya 辉夜待办",
                  size=22.0,
                  weight=@kaguya.FontWeight::Bold,
                  color=@kaguya.Color::hex(0x4F46E5U),
                ),
                @kaguya.text(
                  "纯 MoonBit 原生桌面 GUI · 原生抗锯齿字体 + IME",
                  size=12.0,
                  color=@kaguya.Color::hex(0x64748BU),
                ),
              ]),
              @kaguya.row(
                padding=@kaguya.Edge::symmetric(vertical=6.0, horizontal=12.0),
                bg=Some(@kaguya.Color::hex(0xEEF2FFU)),
                radius=12.0,
                children=[
                  @kaguya.text_dyn(
                    fn() {
                      let left = remaining_count.get()
                      let total = items.get().length()
                      "待办 \{left} / 共 \{total}"
                    },
                    size=12.0,
                    weight=@kaguya.FontWeight::SemiBold,
                    color=@kaguya.Color::hex(0x4338CAU),
                  ),
                ],
              ),
            ],
          ),
          // Input row: TextInput + Add button
          @kaguya.row(
            gap=10.0,
            width=@kaguya.Size::Fill,
            align=@kaguya.Align::Center,
            children=[
              @kaguya.text_input(
                draft,
                placeholder="输入新任务（支持中文输入法）...",
                width=@kaguya.Size::Px(376.0),
                test_id=Some("todo-input"),
                on_submit=fn(_) { add_todo() },
              ),
              @kaguya.button(
                "+ 添加",
                variant=@kaguya.ButtonVariant::Primary,
                test_id=Some("todo-add"),
                on_click=add_todo,
              ),
            ],
          ),
          // Filter bar: All / Active / Done + Clear Done
          @kaguya.row(
            width=@kaguya.Size::Fill,
            align=@kaguya.Align::Center,
            justify=@kaguya.Justify::SpaceBetween,
            children=[
              @kaguya.row(gap=6.0, children=[
                filter_tab("全部", TodoFilter::All),
                filter_tab("未完成", TodoFilter::Active),
                filter_tab("已完成", TodoFilter::Done),
              ]),
              @kaguya.button(
                "清理已完成",
                variant=@kaguya.ButtonVariant::Secondary,
                on_click=clear_done,
              ),
            ],
          ),
          // Todo list or empty state
          @kaguya.show(
            fn() { visible_items().length() > 0 },
            fallback=fn() {
              @kaguya.row(
                width=@kaguya.Size::Fill,
                padding=@kaguya.Edge::all(18.0),
                justify=@kaguya.Justify::Center,
                bg=Some(@kaguya.Color::hex(0xF8FAFCU)),
                radius=10.0,
                border_width=Some(1.0),
                border_color=Some(@kaguya.Color::hex(0xE2E8F0U)),
                children=[
                  @kaguya.text(
                    "当前列表为空，在上方添加一条任务吧！",
                    size=13.0,
                    color=@kaguya.Color::hex(0x64748BU),
                  ),
                ],
              )
            },
            fn() {
              @kaguya.for_each(
                visible_items,
                key=fn(item) { item.id },
                gap=8.0,
                fn(item) {
                  @kaguya.row(
                    gap=10.0,
                    width=@kaguya.Size::Px(474.0),
                    padding=@kaguya.Edge::symmetric(
                      vertical=8.0,
                      horizontal=12.0,
                    ),
                    align=@kaguya.Align::Center,
                    justify=@kaguya.Justify::SpaceBetween,
                    bg=Some(@kaguya.Color::hex(0xF8FAFCU)),
                    radius=10.0,
                    border_width=Some(1.0),
                    border_color=Some(@kaguya.Color::hex(0xE2E8F0U)),
                    children=[
                      @kaguya.row(gap=10.0, align=@kaguya.Align::Center, children=[
                        @kaguya.show(
                          fn() { item.done.get() },
                          fallback=fn() {
                            @kaguya.button(
                              "[ ]",
                              variant=@kaguya.ButtonVariant::Secondary,
                              on_click=fn() { item.done.set(true) },
                            )
                          },
                          fn() {
                            @kaguya.button(
                              "[x]",
                              variant=@kaguya.ButtonVariant::Primary,
                              on_click=fn() { item.done.set(false) },
                            )
                          },
                        ),
                        @kaguya.show(
                          fn() { item.done.get() },
                          fallback=fn() {
                            @kaguya.text(
                              item.title,
                              size=14.0,
                              color=@kaguya.Color::hex(0x0F172AU),
                            )
                          },
                          fn() {
                            @kaguya.text(
                              item.title,
                              size=14.0,
                              color=@kaguya.Color::hex(0x94A3B8U),
                            )
                          },
                        ),
                      ]),
                      @kaguya.button(
                        "X",
                        variant=@kaguya.ButtonVariant::Danger,
                        on_click=fn() { remove_todo(item.id) },
                      ),
                    ],
                  )
                },
              )
            },
          ),
        ],
      ),
    ],
  )
}

///|
fn main {
  let args = @env.args()
  let mut capture_png_path : String? = None
  let mut parity_check = false
  let mut i = 1
  while i < args.length() {
    if args[i] == "--capture-png" && i + 1 < args.length() {
      capture_png_path = Some(args[i + 1])
      i = i + 2
    } else if args[i] == "--parity-check" {
      parity_check = true
      i = i + 1
    } else {
      i = i + 1
    }
  }
  @platform_window.install_native_text_renderer()
  let app = @kaguya.HeadlessApp::new(width=560, height=520)
  let (_, scope) = @kaguya.mount_headless_direct(app, desktop_todo_app)
  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Kaguya 辉夜待办 — Native (\{@platform_window.platform_backend_name()})",
      width=560,
      height=520,
      headless=false,
    ),
  )
  let bg = @kaguya.Color::hex(0xEEF2F6U)
  let info = win.renderer_info()
  println(
    "[kaguya] platform=\{@platform_window.platform_backend_name()} renderer=\{info.backend_name} gpu=\{info.is_gpu_accelerated} adapter=\"\{info.gpu_adapter}\" fallback=\"\{info.fallback_reason}\"",
  )
  if capture_png_path is Some(_) || parity_check {
    app.set_scale_factor(win.scale_factor())
    app.advance(ms=0.0)
    let _ = win.render_and_present(app, bg~)
    match win.capture_framebuffer() {
      Some(gpu_fb) => {
        if capture_png_path is Some(out_path) {
          let png = @engine_core.encode_png(gpu_fb)
          let ok = @platform_window.write_png_file(out_path, png)
          println(
            "[kaguya] capture_png ok=\{ok} size=\{gpu_fb.width()}x\{gpu_fb.height()} bytes=\{png.length()} path=\{out_path}",
          )
        }
        if parity_check {
          let cpu_fb = app.render_framebuffer(bg~)
          let diff = @engine_core.diff_framebuffer(gpu_fb, cpu_fb, tolerance=2)
          println(
            "[kaguya] gpu_vs_cpu_parity dim_mismatch=\{diff.dimension_mismatch} diff_pixels=\{diff.different_pixels}/\{diff.total_pixels} max_channel_delta=\{diff.max_channel_delta}",
          )
        }
      }
      None => println("[kaguya] capture_framebuffer returned None")
    }
    win.close()
  } else {
    win.run_loop(app, bg~)
  }
  scope.dispose()
  @platform_window.clear_native_text_renderer()
  @ui_protocol.clear_direct_sink()
}
