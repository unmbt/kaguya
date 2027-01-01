///|
/// Pure MoonBit main-thread UI task dispatch queue & typed `UiChannel[T]` (dual-target, zero FFI).
/// Native hosts (e.g. `platform_window`) inject `win.wake()` via `set_ui_wake_hook(...)` and call
/// `drain_ui_tasks()` on the GUI main thread before each frame flush, guaranteeing all Signal
/// mutations occur safely inside a single batched wave on the UI thread.
priv struct UiDispatchState {
  mut queue : Array[() -> Unit]
  mut wake_hook : (() -> Unit)?
  pollers : Map[String, () -> Int32]
  mut poller_snapshot : Array[() -> Int32]
}

///|
let ui_dispatch : UiDispatchState = {
  queue: [],
  wake_hook: None,
  pollers: {},
  poller_snapshot: [],
}

///|
fn rebuild_poller_snapshot() -> Unit {
  let snap : Array[() -> Int32] = Array(capacity=ui_dispatch.pollers.length())
  for _, f in ui_dispatch.pollers {
    snap.push(f)
  }
  ui_dispatch.poller_snapshot = snap
}

///|
/// Register a main-thread poller invoked automatically during `drain_ui_tasks()`
/// (used by native async backends such as `ui_net/native` to deliver completions on the UI thread).
pub fn register_ui_poller(key : String, poller : () -> Int32) -> Unit {
  ui_dispatch.pollers[key] = poller
  rebuild_poller_snapshot()
}

///|
/// Unregister a previously registered main-thread poller.
pub fn unregister_ui_poller(key : String) -> Unit {
  ui_dispatch.pollers.remove(key)
  rebuild_poller_snapshot()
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
  let snap = ui_dispatch.poller_snapshot
  if snap.length() > 0 {
    for f in snap {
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
  mut head : Int32
  mut closed : Bool
  mut drain_scheduled : Bool
  on_message : ((T) -> Unit)?
}

///|
/// Create a `UiChannel[T]` for delivering values onto the UI main thread.
pub fn[T] create_channel(on_message? : (T) -> Unit) -> UiChannel[T] {
  { buffer: [], head: 0, closed: false, drain_scheduled: false, on_message, }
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
            self.head = 0
            return
          }
          let items = self.buffer
          let start = self.head
          self.buffer = []
          self.head = 0
          for i in start..<items.length() {
            if self.closed {
              break
            }
            handler(items[i])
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
  let len = self.buffer.length()
  if self.head >= len {
    return None
  }
  let item = self.buffer[self.head]
  self.head = self.head + 1
  if self.head >= len {
    self.buffer = []
    self.head = 0
  } else if self.head >= 32 && self.head * 2 >= len {
    let rem = len - self.head
    let compact : Array[T] = Array(capacity=rem)
    for i in self.head..<len {
      compact.push(self.buffer[i])
    }
    self.buffer = compact
    self.head = 0
  }
  Some(item)
}

///|
/// Drain all buffered messages in FIFO order.
pub fn[T] UiChannel::drain(self : UiChannel[T]) -> Array[T] {
  let start = self.head
  let items = self.buffer
  self.buffer = []
  self.head = 0
  if start == 0 {
    items
  } else {
    let out : Array[T] = Array(capacity=items.length() - start)
    for i in start..<items.length() {
      out.push(items[i])
    }
    out
  }
}

///|
/// Return the number of messages currently buffered in this channel.
pub fn[T] UiChannel::pending_count(self : UiChannel[T]) -> Int32 {
  self.buffer.length() - self.head
}

///|
/// Close the channel, discarding buffered unread messages and rejecting future `send` calls.
pub fn[T] UiChannel::close(self : UiChannel[T]) -> Unit {
  self.closed = true
  self.buffer = []
  self.head = 0
}

///|
/// Return whether this channel has been closed.
pub fn[T] UiChannel::is_closed(self : UiChannel[T]) -> Bool {
  self.closed
}
