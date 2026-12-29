///|
/// Shared card container style composed via `Style::of([...])` (Run-once static folded).
fn demo_card_style(w_px : Float) -> @ui_dsl.Style {
  @ui_dsl.Style::of([
    @ui_dsl.gap(12.0),
    @ui_dsl.pad(20.0),
    @ui_dsl.w(w_px),
    @ui_dsl.bg(@ui_protocol.Color::hex(0xFFFFFFU)),
    @ui_dsl.radius(12.0),
    @ui_dsl.border(1.0, @ui_dsl.theme_border()),
  ])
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
      @ui_dsl.text_dyn(
        fn() { "Count: \{count.get()} (x2 = \{doubled.get()})" },
        test_id="counter-value",
      ),
      @ui_dsl.show(
        fn() { count.get() >= 5 },
        fallback=fn() {
          @ui_dsl.text(
            "Keep clicking",
            size=12.0,
            color=@ui_dsl.theme_text_muted(),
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
      let label = draft.peek()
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
    let row_style = @ui_dsl.Style::of([
      @ui_dsl.gap(8.0),
      @ui_dsl.pad_xy(8.0, 4.0),
      @ui_dsl.bg(@ui_dsl.theme_surface_secondary()),
      @ui_dsl.radius(6.0),
    ])
    @ui_dsl.column(style=demo_card_style(420.0), test_id="todo-card", children=[
      @ui_dsl.text("Kaguya Todo", size=18.0, weight=Bold),
      @ui_dsl.row(gap=8.0, children=[
        @ui_widgets.text_input(
          draft,
          placeholder="Add task...",
          width=Px(240.0),
          test_id="todo-input",
          on_submit=fn(_) { add_todo() },
        ),
        @ui_widgets.button(
          "Add",
          variant=Primary,
          test_id="todo-add",
          on_click=add_todo,
        ),
      ]),
      @ui_dsl.for_each(
        fn() { items.get() },
        key=fn(item) { item.id },
        gap=6.0,
        test_id="todo-list",
        fn(item) {
          @ui_dsl.row(style=row_style, test_id="todo-item-\{item.id}", children=[
            @ui_dsl.text(item.title),
          ])
        },
      ),
    ])
  })
}
