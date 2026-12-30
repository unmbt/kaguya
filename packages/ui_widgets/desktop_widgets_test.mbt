///|
test "ui_widgets: ToastStore push, dismiss, clear" {
  let store = @ui_widgets.ToastStore::new()
  let id1 = store.push(
    "Saved",
    description="All changes persisted",
    variant=@ui_widgets.ToastVariant::Success,
  )
  let id2 = store.push("Warning", variant=@ui_widgets.ToastVariant::Warning)
  assert_eq(store.items.peek().length(), 2)
  store.dismiss(id1)
  assert_eq(store.items.peek().length(), 1)
  assert_eq(store.items.peek()[0].id, id2)
  store.clear()
  assert_eq(store.items.peek().length(), 0)
}
