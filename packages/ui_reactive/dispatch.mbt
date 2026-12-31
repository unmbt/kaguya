///|
/// Pure MoonBit main-thread UI task dispatch queue & typed `UiChannel[T]` (dual-target, zero FFI).
/// Native hosts (e.g. `platform_window`) inject `win.wake()` via `set_ui_wake_hook(...)` and call
/// `drain_ui_tasks()` on the GUI main thread before each frame flush, guaranteeing all Signal
/// mutations occur safely inside a single batched wave on the UI thread.
priv struct UiDispatchState {
  mut queue : Array[() -> Unit]
  mut wake_hook : (() -> Unit)?
  pollers : Map[String, () -> Int32]
}

///|
let ui_dispatch : UiDispatchState = { queue: [], wake_hook: None, pollers: {}, }

///|
/// Register a main-thread poller invoked automatically during `drain_ui_tasks()`
/// (used by native async backends such as `ui_net/native` to deliver completions on the UI thread).
pub fn register_ui_poller(key : String, poller : () -> Int32) -> Unit {
  ui_dispatch.pollers[key] = poller
}

///|
/// Unregister a previously registered main-thread poller.
pub fn unregister_ui_poller(key : String) -> Unit {
  ui_dispatch.pollers.remove(key)
}

///|
/// Install or clear the host event-loop wake hook invoked whenever `schedule_on_ui`
/// or `UiChannel::send` enqueues work for the GUI main thread.
pub fn set_ui_wake_hook(hook : (() -> Unit)?) -> Unit {
  ui_dispatch.wake_hook = hook
}

///|
fn trigger_ui_wake() -> Unit {
  if ui_dispatch.wake_hook is Some(wake) {
    wake()
  }
}

///|
/// Enqueue a closure to execute on the GUI main thread during the next `drain_ui_tasks()` wave.
/// Immediately signals the registered wake hook (e.g. `NativeWindow::wake`) so idle event loops
/// wake with zero polling latency.
pub fn schedule_on_ui(task : () -> Unit) -> Unit {
  ui_dispatch.queue.push(task)
  trigger_ui_wake()
}

///|
/// Return whether there are queued main-thread UI tasks awaiting `drain_ui_tasks()`.
pub fn has_pending_ui_tasks() -> Bool {
  ui_dispatch.queue.length() > 0
}

///|
/// Execute all currently queued UI tasks synchronously inside a single reactive `batch(...)`
/// wave on the main thread, returning the number of tasks executed.
pub fn drain_ui_tasks() -> Int32 {
  let mut polled : Int32 = 0
  if ui_dispatch.pollers.length() > 0 {
    let fns : Array[() -> Int32] = []
    for _, f in ui_dispatch.pollers {
      fns.push(f)
    }
    for f in fns {
      polled = polled + f()
    }
  }
  if ui_dispatch.queue.length() == 0 {
    return polled
  }
  let tasks = ui_dispatch.queue
  ui_dispatch.queue = []
  let count = tasks.length()
  batch(fn() {
    for task in tasks {
      task()
    }
  })
  polled + count
}

///|
/// Typed main-thread delivery channel decoupling external async completions from reactive state.
/// When constructed with `on_message`, incoming messages automatically schedule a main-thread
/// drain via `schedule_on_ui`; without `on_message`, callers poll `try_recv()` / `drain()`.
pub struct UiChannel[T] {
  mut buffer : Array[T]
  mut closed : Bool
  mut drain_scheduled : Bool
  on_message : ((T) -> Unit)?
}

///|
/// Create a `UiChannel[T]` for delivering values onto the UI main thread.
pub fn[T] create_channel(on_message? : (T) -> Unit) -> UiChannel[T] {
  { buffer: [], closed: false, drain_scheduled: false, on_message, }
}

///|
/// Create a `UiChannel[T]` scoped to the active `ReactiveScope` (automatically closes on dispose).
pub fn[T] use_channel(on_message? : (T) -> Unit) -> UiChannel[T] {
  let ch = create_channel(on_message?)
  on_cleanup(fn() { ch.close() })
  ch
}

///|
/// Push `msg` into the channel and wake the UI loop. Returns `false` if the channel is closed.
pub fn[T] UiChannel::send(self : UiChannel[T], msg : T) -> Bool {
  if self.closed {
    return false
  }
  self.buffer.push(msg)
  match self.on_message {
    Some(handler) =>
      if !self.drain_scheduled {
        self.drain_scheduled = true
        schedule_on_ui(fn() {
          self.drain_scheduled = false
          if self.closed {
            self.buffer = []
            return
          }
          let items = self.buffer
          self.buffer = []
          for item in items {
            if self.closed {
              break
            }
            handler(item)
          }
        })
      }
    None => trigger_ui_wake()
  }
  true
}

///|
/// Pop the oldest buffered message without blocking, or `None` if empty.
pub fn[T] UiChannel::try_recv(self : UiChannel[T]) -> T? {
  if self.buffer.length() == 0 {
    return None
  }
  Some(self.buffer.remove(0))
}

///|
/// Drain all buffered messages in FIFO order.
pub fn[T] UiChannel::drain(self : UiChannel[T]) -> Array[T] {
  let out = self.buffer
  self.buffer = []
  out
}

///|
/// Return the number of messages currently buffered in this channel.
pub fn[T] UiChannel::pending_count(self : UiChannel[T]) -> Int32 {
  self.buffer.length()
}

///|
/// Close the channel, discarding buffered unread messages and rejecting future `send` calls.
pub fn[T] UiChannel::close(self : UiChannel[T]) -> Unit {
  self.closed = true
  self.buffer = []
}

///|
/// Return whether this channel has been closed.
pub fn[T] UiChannel::is_closed(self : UiChannel[T]) -> Bool {
  self.closed
}
