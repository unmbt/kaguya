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
    @ui_dsl.column(
      gap=12.0,
      padding=@ui_protocol.Edge::all(20.0),
      width=@ui_protocol.Size::Px(360.0),
      bg=Some(@ui_protocol.Color::hex(0xFFFFFFU)),
      radius=12.0,
      border_width=Some(1.0),
      border_color=Some(@ui_dsl.theme_border()),
      test_id=Some("counter-card"),
      children=[
        @ui_dsl.text(
          title,
          size=18.0,
          weight=@ui_protocol.FontWeight::Bold,
          color=accent,
          test_id=Some("counter-title"),
        ),
        @ui_dsl.text_dyn(
          fn() { "Count: \{count.get()} (x2 = \{doubled.get()})" },
          size=14.0,
          test_id=Some("counter-value"),
        ),
        @ui_dsl.show(
          fn() { count.get() >= 5 },
          fallback=fn() {
            @ui_dsl.text(
              "Keep clicking",
              size=12.0,
              color=@ui_dsl.theme_text_muted(),
              test_id=Some("counter-badge"),
            )
          },
          fn() {
            @ui_dsl.text(
              "Milestone reached!",
              size=12.0,
              weight=@ui_protocol.FontWeight::Bold,
              color=accent,
              test_id=Some("counter-badge"),
            )
          },
        ),
        @ui_dsl.row(gap=8.0, children=[
          @ui_widgets.button(
            "-1",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id=Some("btn-dec"),
            on_click=fn() { count.update(fn(n) { n - 1 }) },
          ),
          @ui_widgets.button(
            "+1",
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id=Some("btn-inc"),
            on_click=fn() { count.update(fn(n) { n + 1 }) },
          ),
        ]),
      ],
    )
  })
}

///|
/// Pure MoonBit Todo list item serialized across HMR via JSON state storage.
#derive(Eq, Debug)
pub(all) struct TodoItem {
  id : Int32
  title : String
  done : Bool
}

///|
pub impl ToJson for TodoItem with fn to_json(self) {
  {
    "id": Json::number(self.id.to_double()),
    "title": Json::string(self.title),
    "done": Json::boolean(self.done),
  }
}

///|
pub impl @json.FromJson for TodoItem with fn from_json(json, path) {
  match json {
    Object(map) => {
      let id : Int32 = match map.get("id") {
        Some(v) => @json.from_json(v, path~)
        None => raise @json.JsonDecodeError((path, "missing id"))
      }
      let title : String = match map.get("title") {
        Some(v) => @json.from_json(v, path~)
        None => raise @json.JsonDecodeError((path, "missing title"))
      }
      let done : Bool = match map.get("done") {
        Some(v) => @json.from_json(v, path~)
        None => raise @json.JsonDecodeError((path, "missing done"))
      }
      { id, title, done, }
    }
    _ => raise @json.JsonDecodeError((path, "expected TodoItem object"))
  }
}

///|
/// Pure MoonBit Todo demo component demonstrating `text_input`, `for_each`, `show`,
/// and structured JSON retained state across HMR.
pub fn todo_app() -> @ui_dsl.Node {
  @ui_dsl.component("demo/todo::todo_app", fn() {
    let draft = @ui_reactive.use_signal_retained("draft", "")
    let next_id = @ui_reactive.use_signal_retained("next_id", 2)
    let items : @ui_reactive.Signal[Array[TodoItem]] = @ui_reactive.use_signal_json(
      "items",
      "Array[TodoItem]",
      [{ id: 1, title: "Ship Kaguya", done: false, }],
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
    @ui_dsl.column(
      gap=12.0,
      padding=@ui_protocol.Edge::all(20.0),
      width=@ui_protocol.Size::Px(420.0),
      bg=Some(@ui_protocol.Color::hex(0xFFFFFFU)),
      radius=12.0,
      border_width=Some(1.0),
      border_color=Some(@ui_dsl.theme_border()),
      test_id=Some("todo-card"),
      children=[
        @ui_dsl.text(
          "Kaguya Todo",
          size=18.0,
          weight=@ui_protocol.FontWeight::Bold,
        ),
        @ui_dsl.row(gap=8.0, children=[
          @ui_widgets.text_input(
            draft,
            placeholder="Add task...",
            width=@ui_protocol.Size::Px(240.0),
            test_id=Some("todo-input"),
            on_submit=fn(_) { add_todo() },
          ),
          @ui_widgets.button(
            "Add",
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id=Some("todo-add"),
            on_click=add_todo,
          ),
        ]),
        @ui_dsl.for_each(
          fn() { items.get() },
          key=fn(item) { item.id },
          gap=6.0,
          test_id=Some("todo-list"),
          fn(item) {
            @ui_dsl.row(
              gap=8.0,
              padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=8.0),
              bg=Some(@ui_dsl.theme_surface_secondary()),
              radius=6.0,
              test_id=Some("todo-item-\{item.id}"),
              children=[@ui_dsl.text(item.title, size=14.0)],
            )
          },
        ),
      ],
    )
  })
}
