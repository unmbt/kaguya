///|
/// Shared card container style composed via `Style::of([...])` with reactive theme bindings.
fn demo_card_style(w_px : Float) -> @ui_dsl.Style {
  @ui_dsl.Style::of([
    @ui_dsl.gap(12.0),
    @ui_dsl.pad(20.0),
    @ui_dsl.w(w_px),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
    @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_lg }),
    @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
    @ui_dsl.animate(@ui_dsl.theme_transition()),
  ])
}

///|
fn demo_themed_text(
  content : String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=if muted { t0.text_muted } else { t0.text_primary },
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight,
      color: if muted {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
fn demo_themed_text_dyn(
  content : () -> String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=if muted { t0.text_muted } else { t0.text_primary },
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight,
      color: if muted {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
/// Pure MoonBit Counter demo component with retained keyed state and derived memo.
/// Compiles identically for Native Release AOT and JS Dev HMR execution.
pub fn counter_app(
  title~ : String = "Kaguya Counter",
  accent~ : @ui_protocol.Color = @ui_dsl.theme_accent_primary(),
  on_mount~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  @ui_dsl.component("demo/counter::counter_app", fn() {
    on_mount()
    let count = @ui_reactive.use_signal_retained("count", 0)
    let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })
    @ui_dsl.column(style=demo_card_style(360.0), test_id="counter-card", children=[
      @ui_dsl.text(
        title,
        size=18.0,
        weight=Bold,
        color=accent,
        test_id="counter-title",
      ),
      demo_themed_text_dyn(
        fn() { "Count: \{count.get()} (x2 = \{doubled.get()})" },
        test_id="counter-value",
      ),
      @ui_dsl.show(
        fn() { count.get() >= 5 },
        fallback=fn() {
          demo_themed_text(
            "Keep clicking",
            size=12.0,
            muted=true,
            test_id="counter-badge",
          )
        },
        fn() {
          @ui_dsl.text(
            "Milestone reached!",
            size=12.0,
            weight=Bold,
            color=accent,
            test_id="counter-badge",
          )
        },
      ),
      @ui_dsl.row(gap=8.0, children=[
        @ui_widgets.button("-1", variant=Secondary, test_id="btn-dec", on_click=fn() {
          count.update(fn(n) { n - 1 })
        }),
        @ui_widgets.button("+1", variant=Primary, test_id="btn-inc", on_click=fn() {
          count.update(fn(n) { n + 1 })
        }),
      ]),
    ])
  })
}

///|
/// Pure MoonBit Todo list item serialized across HMR via `#derive(ToJson, FromJson)`.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct TodoItem {
  id : Int32
  title : String
  done : Bool
}

///|
/// Pure MoonBit Todo demo component demonstrating `text_input`, `for_each`, `show`,
/// interactive completion toggling, item deletion, reactive Light/Dark theming,
/// and zero-boilerplate JSON retained state via `use_state`.
pub fn todo_app() -> @ui_dsl.Node {
  @ui_dsl.component("demo/todo::todo_app", fn() {
    let draft = @ui_reactive.use_signal_retained("draft", "")
    let next_id = @ui_reactive.use_signal_retained("next_id", 2)
    let items : @ui_reactive.Signal[Array[TodoItem]] = @ui_reactive.use_state(
      "items",
      [{ id: 1, title: "Ship Kaguya", done: false, }],
      type_tag="Array[TodoItem]",
    )
    let add_todo = fn() {
      let label = draft.peek().trim().to_owned()
      if label.length() == 0 {
        return
      }
      let id = next_id.peek()
      next_id.set(id + 1)
      let copy = items.peek().copy()
      copy.push({ id, title: label, done: false, })
      items.set(copy)
      draft.set("")
    }
    let toggle_todo = fn(target_id : Int32, next_done : Bool) {
      let cur = items.peek()
      let updated : Array[TodoItem] = []
      for it in cur {
        if it.id == target_id {
          updated.push({ ..it, done: next_done, })
        } else {
          updated.push(it)
        }
      }
      items.set(updated)
    }
    let delete_todo = fn(target_id : Int32) {
      let cur = items.peek()
      let updated : Array[TodoItem] = []
      for it in cur {
        if it.id != target_id {
          updated.push(it)
        }
      }
      items.set(updated)
    }
    let row_style = @ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.gap(8.0),
      @ui_dsl.pad_xy(10.0, 6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ])
    @ui_dsl.column(style=demo_card_style(420.0), test_id="todo-card", children=[
      @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
        demo_themed_text("Kaguya Todo", size=18.0, weight=Bold),
        demo_themed_text_dyn(
          fn() {
            let list = items.get()
            let mut done_n = 0
            for it in list {
              if it.done {
                done_n = done_n + 1
              }
            }
            "\{done_n}/\{list.length()} done"
          },
          size=12.0,
          muted=true,
          test_id="todo-summary",
        ),
      ]),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        align=@ui_protocol.Align::Center,
        children=[
          @ui_widgets.text_input(
            draft,
            placeholder="Add task...",
            width=Px(260.0),
            test_id="todo-input",
            on_submit=fn(_) { add_todo() },
          ),
          @ui_widgets.button(
            "Add",
            variant=Primary,
            test_id="todo-add",
            on_click=add_todo,
          ),
        ],
      ),
      @ui_dsl.show(
        fn() { items.get().length() == 0 },
        fallback=fn() {
          @ui_dsl.for_each(
            fn() { items.get() },
            key=fn(item) { item.id },
            gap=6.0,
            test_id="todo-list",
            fn(item) {
              let item_id = item.id
              let done_sig = @ui_reactive.use_signal(item.done)
              @ui_dsl.row(style=row_style, test_id="todo-item-\{item_id}", children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.flex_grow(1.0),
                    @ui_dsl.shrinkable(),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                  ]),
                  children=[
                    @ui_widgets.checkbox(
                      done_sig,
                      label=item.title,
                      test_id="todo-toggle-\{item_id}",
                      on_change=fn(checked) { toggle_todo(item_id, checked) },
                    ),
                  ],
                ),
                @ui_widgets.button(
                  "Delete",
                  variant=@ui_widgets.ButtonVariant::Ghost,
                  size=@ui_dsl.ControlSize::Small,
                  test_id="todo-delete-\{item_id}",
                  on_click=fn() { delete_todo(item_id) },
                ),
              ])
            },
          )
        },
        fn() {
          demo_themed_text(
            "No tasks yet. Add one above!",
            size=13.0,
            muted=true,
            test_id="todo-empty",
          )
        },
      ),
    ])
  })
}
