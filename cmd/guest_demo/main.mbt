///|
extern "js" fn install_demo_exports(
  mount_counter : () -> Unit,
  mount_todo : () -> Unit,
  swap_counter : (String, UInt32) -> Int32,
) -> Unit =
  #|(mountCounter, mountTodo, swapCounter) => {
  #|  globalThis.__kaguya_demo_mount_counter = mountCounter;
  #|  globalThis.__kaguya_demo_mount_todo = mountTodo;
  #|  globalThis.__kaguya_demo_swap_counter = swapCounter;
  #|}

///|
/// JavaScript Dev Guest entry point exposing pure MoonBit Counter & Todo demos
/// over `V8Buffer` command streaming and `HostStateStore` externalized signals.
fn main {
  @ui_protocol.install_event_bridge()
  let active_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let reset_mount = fn() {
    if active_scope.val is Some(old) {
      old.dispose()
      active_scope.val = None
    }
    @ui_protocol.reset_bridge()
    @ui_dsl.reset_dsl_mounts()
  }
  let mount_counter = fn() {
    reset_mount()
    let (_, scope) = @ui_reactive.with_scope(fn() { @demo_apps.counter_app() })
    active_scope.val = Some(scope)
    let _ = @ui_protocol.flush_frame()
  }
  let mount_todo = fn() {
    reset_mount()
    let (_, scope) = @ui_reactive.with_scope(fn() { @demo_apps.todo_app() })
    active_scope.val = Some(scope)
    let _ = @ui_protocol.flush_frame()
  }
  let swap_counter = fn(next_title : String, accent_hex : UInt32) -> Int32 {
    let swapped = @ui_dsl.hot_swap_component("demo/counter::counter_app", fn() {
      @demo_apps.counter_app(
        title=next_title,
        accent=@ui_protocol.Color::hex(accent_hex),
      )
    })
    let _ = @ui_protocol.flush_frame()
    swapped
  }
  install_demo_exports(mount_counter, mount_todo, swap_counter)
}
