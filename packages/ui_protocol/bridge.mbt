///|
/// Default automatic segmented flush threshold (3 MiB, safely below 4 MiB shared buffer).
pub const DEFAULT_AUTO_FLUSH_BYTES : Int32 = 3 * 1024 * 1024

///|
/// Agent-accessible offscreen controller attached to virtualized lists and scrollable views.
pub(all) struct SemanticListController {
  scroll_to_index : (Int32) -> Bool
  scroll_page : (Bool) -> Bool
  query : (String) -> Array[Int32]
}

///|
/// Active bridge runtime state managing node allocation and command batching.
priv struct BridgeState {
  mut next_node_id : UInt32
  mut next_handler_id : UInt32
  mut auto_flush_bytes : Int32
  mut tx_depth : Int32
  writer : CommandWriter
  mut direct_sink : ((Command) -> Unit)?
  mut batch_sink : ((Bytes) -> Int32)?
  handlers : Map[UInt32, (EventFrame) -> Unit]
  list_controllers : Map[UInt32, SemanticListController]
  mut clipboard_text : String
  mut clipboard_get_hook : (() -> String)?
  mut clipboard_set_hook : ((String) -> Unit)?
  mut clipboard_image : ClipboardImage?
  mut clipboard_img_get_hook : (() -> ClipboardImage?)?
  mut clipboard_img_set_hook : ((ClipboardImage) -> Unit)?
  mut focus_hook : ((NodeId) -> Unit)?
  mut last_pointer_x : Float
  mut last_pointer_y : Float
  mut has_last_pointer : Bool
  mut viewport_w : Float
  mut viewport_h : Float
  mut async_task_begin_hook : (() -> Unit)?
  mut async_task_end_hook : (() -> Unit)?
  mut post_layout_hook : (() -> Unit)?
  mut frame_step_hook : ((Double) -> Unit)?
  mut text_hit_test_hook : ((NodeId, Float, Float) -> Int32?)?
  mut scroll_to_hook : ((NodeId, Float, Float, Bool) -> Unit)?
  mut wall_clock_hook : (() -> (Int32, Int32, Int32, Int32, Int32, Int32))?
  mut active_frame_timers : Int32
}

///|
let bridge_state : BridgeState = transport_shared_bridge_state({
  next_node_id: 1U,
  next_handler_id: 1U,
  auto_flush_bytes: DEFAULT_AUTO_FLUSH_BYTES,
  tx_depth: 0,
  writer: CommandWriter::new(),
  direct_sink: None,
  batch_sink: None,
  handlers: {},
  list_controllers: {},
  clipboard_text: "",
  clipboard_get_hook: None,
  clipboard_set_hook: None,
  clipboard_image: None,
  clipboard_img_get_hook: None,
  clipboard_img_set_hook: None,
  focus_hook: None,
  last_pointer_x: 0.0,
  last_pointer_y: 0.0,
  has_last_pointer: false,
  viewport_w: 800.0,
  viewport_h: 600.0,
  async_task_begin_hook: None,
  async_task_end_hook: None,
  post_layout_hook: None,
  frame_step_hook: None,
  text_hit_test_hook: None,
  scroll_to_hook: None,
  wall_clock_hook: None,
  active_frame_timers: 0,
})

///|
/// Reset bridge allocators, pending command buffer, and handler registry.
pub fn reset_bridge() -> Unit {
  bridge_state.next_node_id = 1U
  bridge_state.next_handler_id = 1U
  bridge_state.auto_flush_bytes = DEFAULT_AUTO_FLUSH_BYTES
  bridge_state.tx_depth = 0
  bridge_state.writer.reset()
  bridge_state.handlers.clear()
  bridge_state.list_controllers.clear()
  bridge_state.clipboard_text = ""
  bridge_state.clipboard_image = None
  bridge_state.has_last_pointer = false
  bridge_state.active_frame_timers = 0
}

///|
/// Register an offscreen semantic list controller for `node_id` (used by `virtual_list`).
pub fn register_list_controller(
  node_id : NodeId,
  controller : SemanticListController,
) -> Unit {
  bridge_state.list_controllers[node_id.value] = controller
}

///|
/// Unregister a previously registered semantic list controller for `node_id`.
pub fn unregister_list_controller(node_id : NodeId) -> Unit {
  bridge_state.list_controllers.remove(node_id.value)
}

///|
/// Invoke `scroll_to_index` on a registered semantic list controller, returning true if handled.
pub fn dispatch_list_scroll_to_index(node_id : NodeId, index : Int32) -> Bool {
  match bridge_state.list_controllers.get(node_id.value) {
    Some(ctrl) => (ctrl.scroll_to_index)(index)
    None => false
  }
}

///|
/// Invoke `scroll_page` on a registered semantic list controller, returning true if handled.
pub fn dispatch_list_scroll_page(node_id : NodeId, down : Bool) -> Bool {
  match bridge_state.list_controllers.get(node_id.value) {
    Some(ctrl) => (ctrl.scroll_page)(down)
    None => false
  }
}

///|
/// Invoke data-layer `on_agent_query` on a registered semantic list controller.
pub fn dispatch_list_query(node_id : NodeId, query : String) -> Array[Int32]? {
  match bridge_state.list_controllers.get(node_id.value) {
    Some(ctrl) => Some((ctrl.query)(query))
    None => None
  }
}

///|
/// Return the most recent pointer event position `(x, y)` in logical viewport coordinates, if any.
pub fn last_pointer_pos() -> (Float, Float)? {
  if bridge_state.has_last_pointer {
    Some((bridge_state.last_pointer_x, bridge_state.last_pointer_y))
  } else {
    None
  }
}

///|
/// Record the active logical viewport dimensions `(width, height)` for overlay origin animations.
pub fn set_viewport_size(width : Float, height : Float) -> Unit {
  if width > (0.0 : Float) {
    bridge_state.viewport_w = width
  }
  if height > (0.0 : Float) {
    bridge_state.viewport_h = height
  }
}

///|
/// Read the active logical viewport dimensions `(width, height)`.
pub fn viewport_size() -> (Float, Float) {
  (bridge_state.viewport_w, bridge_state.viewport_h)
}

///|
/// Register host hooks for tracking in-flight asynchronous tasks (used by `HeadlessApp` and `dev_host_v8`
/// so pure dual-target packages such as `ui_query` can report pending async work without importing `engine_core`).
pub fn set_async_task_hooks(
  on_begin : (() -> Unit)?,
  on_end : (() -> Unit)?,
) -> Unit {
  bridge_state.async_task_begin_hook = on_begin
  bridge_state.async_task_end_hook = on_end
}

///|
/// Signal that an asynchronous task has started (forwarded to the active host `pending_tasks` counter).
pub fn begin_async_task() -> Unit {
  if bridge_state.async_task_begin_hook is Some(f) {
    f()
  }
}

///|
/// Signal that an asynchronous task has completed (forwarded to the active host `pending_tasks` counter).
pub fn end_async_task() -> Unit {
  if bridge_state.async_task_end_hook is Some(f) {
    f()
  }
}

///|
/// Register a callback invoked by the engine immediately after layout completes in a frame
/// (used by `ui_dsl` to drain `on_mounted` and `next_frame` callbacks deterministically).
pub fn set_post_layout_hook(hook : (() -> Unit)?) -> Unit {
  bridge_state.post_layout_hook = hook
}

///|
/// Notify registered post-layout listeners that a layout pass has completed.
pub fn notify_post_layout() -> Unit {
  if bridge_state.post_layout_hook is Some(f) {
    f()
  }
}

///|
/// Register a callback invoked by the engine after advancing a frame by `dt_ms`
/// (used by `ui_dsl` to finalize timed exit transitions deterministically).
pub fn set_frame_step_hook(hook : ((Double) -> Unit)?) -> Unit {
  bridge_state.frame_step_hook = hook
}

///|
/// Notify registered frame-step listeners that virtual/real frame time advanced by `dt_ms`.
pub fn notify_frame_step(dt_ms : Double) -> Unit {
  if bridge_state.frame_step_hook is Some(f) {
    f(dt_ms)
  }
}

///|
/// Increment the count of active frame-step timers (keeps native event loop awake until timers settle).
pub fn begin_frame_timer() -> Unit {
  bridge_state.active_frame_timers = bridge_state.active_frame_timers + 1
}

///|
/// Decrement the count of active frame-step timers (returns native event loop to 0% idle CPU at 0).
pub fn end_frame_timer() -> Unit {
  if bridge_state.active_frame_timers > 0 {
    bridge_state.active_frame_timers = bridge_state.active_frame_timers - 1
  }
}

///|
/// Return whether any timed widget (e.g. toast/message auto-dismiss) requires periodic frame ticks.
pub fn has_active_frame_timers() -> Bool {
  bridge_state.active_frame_timers > 0
}

///|
/// Register the engine-backed exact shaped-text hit-test hook `(node_id, local_x, local_y) -> char_index?`.
pub fn set_text_hit_test_hook(
  hook : ((NodeId, Float, Float) -> Int32?)?,
) -> Unit {
  bridge_state.text_hit_test_hook = hook
}

///|
/// Register a wall-clock provider returning `(year, month, day, hour, minute, second)` in local time.
/// Native hosts (`platform_window`) install the OS local clock; Headless tests may inject deterministic time.
pub fn set_wall_clock_hook(
  hook : (() -> (Int32, Int32, Int32, Int32, Int32, Int32))?,
) -> Unit {
  bridge_state.wall_clock_hook = hook
}

///|
/// Return the current local wall-clock `(year, month, day, hour, minute, second)`.
pub fn current_local_datetime() -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  match bridge_state.wall_clock_hook {
    Some(f) => f()
    None => transport_local_datetime()
  }
}

///|
/// Register the engine-backed programmatic scroll hook `(scroll_node_id, x, y, smooth)`.
pub fn set_scroll_to_hook(
  hook : ((NodeId, Float, Float, Bool) -> Unit)?,
) -> Unit {
  bridge_state.scroll_to_hook = hook
}

///|
/// Scroll a `NodeKind::Scroll` container to `(x, y)` (optionally smoothly at 120Hz).
pub fn scroll_to(
  node_id : NodeId,
  x : Float,
  y : Float,
  smooth~ : Bool = true,
) -> Unit {
  if bridge_state.scroll_to_hook is Some(f) {
    f(node_id, x, y, smooth)
  }
}

///|
/// Query the exact logical character index at `(local_x, local_y)` inside a `Text` node using the
/// active engine's shaped/wrapped glyph layout, or `None` when running without a host engine.
pub fn hit_test_text(
  node_id : NodeId,
  local_x : Float,
  local_y : Float,
) -> Int32? {
  match bridge_state.text_hit_test_hook {
    Some(f) => f(node_id, local_x, local_y)
    None => None
  }
}

///|
/// Install a platform-native clipboard backend (e.g., Win32 or X11 clipboard).
pub fn set_clipboard_backend(
  get_text : () -> String,
  set_text : (String) -> Unit,
) -> Unit {
  bridge_state.clipboard_get_hook = Some(get_text)
  bridge_state.clipboard_set_hook = Some(set_text)
}

///|
/// Restore the built-in deterministic in-memory clipboard (used in Headless / JS / Wasm).
pub fn clear_clipboard_backend() -> Unit {
  bridge_state.clipboard_get_hook = None
  bridge_state.clipboard_set_hook = None
}

///|
/// Read plain text from the active clipboard backend (OS clipboard if installed, else in-memory).
pub fn clipboard_get_text() -> String {
  match bridge_state.clipboard_get_hook {
    Some(f) => f()
    None => bridge_state.clipboard_text
  }
}

///|
/// Write plain text to the active clipboard backend (OS clipboard if installed, else in-memory).
pub fn clipboard_set_text(text : String) -> Unit {
  bridge_state.clipboard_text = text
  if bridge_state.clipboard_set_hook is Some(f) {
    f(text)
  }
}

///|
/// Install a platform-native RGBA image clipboard backend.
pub fn set_clipboard_image_backend(
  get_image : () -> ClipboardImage?,
  set_image : (ClipboardImage) -> Unit,
) -> Unit {
  bridge_state.clipboard_img_get_hook = Some(get_image)
  bridge_state.clipboard_img_set_hook = Some(set_image)
}

///|
/// Restore the built-in in-memory RGBA image clipboard.
pub fn clear_clipboard_image_backend() -> Unit {
  bridge_state.clipboard_img_get_hook = None
  bridge_state.clipboard_img_set_hook = None
}

///|
/// Read an RGBA8 image from the active clipboard backend, if present.
pub fn clipboard_get_image() -> ClipboardImage? {
  match bridge_state.clipboard_img_get_hook {
    Some(f) => f()
    None => bridge_state.clipboard_image
  }
}

///|
/// Write an RGBA8 image to the active clipboard backend.
pub fn clipboard_set_image(img : ClipboardImage) -> Unit {
  bridge_state.clipboard_image = Some(img)
  if bridge_state.clipboard_img_set_hook is Some(f) {
    f(img)
  }
}

///|
/// Register a host hook for programmatic focus requests (used by `ui_form`
/// auto-focus on first invalid field and `on_mounted` focus helpers).
pub fn set_focus_hook(hook : ((NodeId) -> Unit)?) -> Unit {
  bridge_state.focus_hook = hook
}

///|
/// Request programmatic focus on `node_id` via the active host focus hook.
pub fn request_focus(node_id : NodeId) -> Unit {
  if bridge_state.focus_hook is Some(f) {
    f(node_id)
  }
}

///|
/// Configure the automatic segmented flush threshold in bytes for batched transport.
pub fn set_auto_flush_threshold(bytes : Int32) -> Unit {
  bridge_state.auto_flush_bytes = if bytes < 64 { 64 } else { bytes }
}

///|
/// Install target-specific reverse event bridge hooks (e.g. `globalThis.__kaguya_dispatch` on JS).
pub fn install_event_bridge() -> Unit {
  transport_install_event_bridge(fn(handler_id, payload) {
    dispatch_event_bytes(handler_id, payload)
  })
}

///|
/// Install a direct in-process command sink (used in Native Release / Headless mode).
pub fn set_direct_sink(sink : (Command) -> Unit) -> Unit {
  bridge_state.direct_sink = Some(sink)
}

///|
/// Clear any installed direct command sink.
pub fn clear_direct_sink() -> Unit {
  bridge_state.direct_sink = None
}

///|
/// Install a custom binary batch sink (e.g., for testing or custom transports).
pub fn set_batch_sink(sink : (Bytes) -> Int32) -> Unit {
  bridge_state.batch_sink = Some(sink)
}

///|
/// Clear any installed binary batch sink.
pub fn clear_batch_sink() -> Unit {
  bridge_state.batch_sink = None
}

///|
/// Allocate the next sequential node identifier.
pub fn alloc_node_id() -> NodeId {
  let id = bridge_state.next_node_id
  bridge_state.next_node_id = id + 1U
  NodeId::new(id)
}

///|
/// Register an event callback and return its stable `HandlerId`.
pub fn register_handler(handler : (EventFrame) -> Unit) -> HandlerId {
  let id = bridge_state.next_handler_id
  bridge_state.next_handler_id = id + 1U
  bridge_state.handlers[id] = handler
  HandlerId::new(id)
}

///|
/// Unregister an event callback handler.
pub fn unregister_handler(handler_id : HandlerId) -> Unit {
  bridge_state.handlers.remove(handler_id.value)
}

///|
/// Dispatch a decoded event frame to a registered handler.
pub fn dispatch_event(handler_id : HandlerId, event : EventFrame) -> Bool {
  match event {
    EventFrame::Pointer(x~, y~, ..) => {
      bridge_state.last_pointer_x = x
      bridge_state.last_pointer_y = y
      bridge_state.has_last_pointer = true
    }
    _ => ()
  }
  match bridge_state.handlers.get(handler_id.value) {
    Some(cb) => {
      cb(event)
      true
    }
    None => false
  }
}

///|
/// Decode a binary event frame, invoke its registered handler, and flush pending commands.
/// Returns `1` if handled, `0` if handler not found, `-1` on decode error, or negative flush error.
pub fn dispatch_event_bytes(handler_id : UInt32, payload : Bytes) -> Int32 {
  let event = decode_event(payload) catch { _ => return -1 }
  let handled = dispatch_event(HandlerId::new(handler_id), event)
  let flush_rc = flush_frame()
  if flush_rc < 0 {
    return flush_rc
  }
  if handled {
    1
  } else {
    0
  }
}

///|
/// Emit a command through the direct sink if installed, otherwise buffer for batch flush.
pub fn emit_command(cmd : Command) -> Unit {
  match bridge_state.direct_sink {
    Some(sink) => sink(cmd)
    None => {
      match cmd {
        Command::BeginTx(..) =>
          bridge_state.tx_depth = bridge_state.tx_depth + 1
        Command::CommitTx(..) =>
          if bridge_state.tx_depth > 0 {
            bridge_state.tx_depth = bridge_state.tx_depth - 1
          }
        _ => ()
      }
      bridge_state.writer.write_command(cmd)
      if bridge_state.writer.byte_len() >= bridge_state.auto_flush_bytes {
        if bridge_state.tx_depth > 0 {
          let _ = flush_chunk()
        } else {
          let _ = flush_frame()
        }
      }
    }
  }
}

///|
/// Emit node creation command.
pub fn emit_create_node(
  id : NodeId,
  kind : NodeKind,
  flags~ : Byte = b'\x00',
  component_slot_id~ : UInt32 = 0U,
) -> Unit {
  emit_command(Command::CreateNode(id~, kind~, flags~, component_slot_id~))
}

///|
/// Emit node removal command.
pub fn emit_remove_node(id : NodeId) -> Unit {
  emit_command(Command::RemoveNode(id~))
}

///|
/// Emit child insertion command.
pub fn emit_insert_child(
  parent : NodeId,
  child : NodeId,
  index~ : Int32 = -1,
) -> Unit {
  emit_command(Command::InsertChild(parent~, child~, index~))
}

///|
/// Emit atomic subtree replacement command.
pub fn emit_replace_subtree(
  parent : NodeId,
  old_root : NodeId,
  new_root : NodeId,
) -> Unit {
  emit_command(Command::ReplaceSubtree(parent~, old_root~, new_root~))
}

///|
/// Emit layout style update command.
pub fn emit_set_layout(id : NodeId, style : LayoutStyle) -> Unit {
  emit_command(Command::SetLayoutStyle(id~, style~))
}

///|
/// Emit paint-only visual style update command.
pub fn emit_set_visual(id : NodeId, style : VisualStyle) -> Unit {
  emit_command(Command::SetVisualStyle(id~, style~))
}

///|
/// Emit transform update command.
pub fn emit_set_transform(id : NodeId, transform : Transform2D) -> Unit {
  emit_command(Command::SetTransform(id~, transform~))
}

///|
/// Emit transform update command with explicit initial spring velocity `(vx, vy)` and stagger `delay_ms`.
pub fn emit_set_transform_with_velocity(
  id : NodeId,
  transform : Transform2D,
  vx~ : Float = 0.0,
  vy~ : Float = 0.0,
  delay_ms~ : Float = 0.0,
) -> Unit {
  emit_command(
    Command::SetTransformWithVelocity(id~, transform~, vx~, vy~, delay_ms~),
  )
}

///|
/// Emit single-flush float32 uniform parameters (up to 32 slots) for a shader effect node.
pub fn emit_set_effect_params(
  id : NodeId,
  effect_id : UInt32,
  slot_offset : UInt16,
  values : Array[Float],
) -> Unit {
  emit_command(Command::SetEffectParams(id~, effect_id~, slot_offset~, values~))
}

///|
/// Bind an independent high-frequency `StreamingSurface` (bypasses shared `u_rgba_atlas`) to `id`.
pub fn emit_set_streaming_surface(
  id : NodeId,
  surface_id : UInt32,
  width : Int32,
  height : Int32,
  filter~ : FilterMode = FilterMode::Linear,
) -> Unit {
  emit_command(
    Command::SetStreamingSurface(id~, surface_id~, width~, height~, filter~),
  )
}

///|
/// Bind a zero-copy `ExternalGpuTexture` handle tagged with its `device_generation` to `id`.
pub fn emit_set_external_texture(
  id : NodeId,
  handle : UInt64,
  generation : UInt64,
  width : Int32,
  height : Int32,
  opacity~ : Float = 1.0,
) -> Unit {
  emit_command(
    Command::SetExternalTexture(
      id~,
      handle~,
      generation~,
      width~,
      height~,
      opacity~,
    ),
  )
}

///|
/// Emit render-thread transition configuration command.
pub fn emit_set_transition(
  id : NodeId,
  prop_bits : UInt32,
  transition : Transition,
) -> Unit {
  emit_command(Command::SetTransition(id~, prop_bits~, transition~))
}

///|
/// Emit text content update command.
pub fn emit_set_text(id : NodeId, content : String) -> Unit {
  emit_command(Command::SetText(id~, content~))
}

///|
/// Emit text typography style update command.
pub fn emit_set_text_style(id : NodeId, style : TextStyle) -> Unit {
  emit_command(Command::SetTextStyle(id~, style~))
}

///|
/// Emit RGBA8 image payload update command for a `NodeKind::Image` node.
pub fn emit_set_image(
  id : NodeId,
  image_id : UInt32,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Unit {
  emit_command(Command::SetImage(id~, image_id~, width~, height~, rgba~))
}

///|
/// Emit caret and text selection range for an editable `NodeKind::Text` node.
pub fn emit_set_text_selection(
  id : NodeId,
  caret : Int32,
  sel_start : Int32,
  sel_end : Int32,
) -> Unit {
  emit_command(Command::SetTextSelection(id~, caret~, sel_start~, sel_end~))
}

///|
/// Emit accessibility semantic metadata delta for a retained node.
pub fn emit_set_semantics(id : NodeId, props : A11yProps) -> Unit {
  emit_command(Command::SetSemantics(id~, props~))
}

///|
/// Emit event binding command.
pub fn emit_bind_event(
  id : NodeId,
  kind : EventKind,
  handler_id : HandlerId,
) -> Unit {
  emit_command(Command::BindEvent(id~, kind~, handler_id~))
}

///|
/// Emit component boundary marker for HMR and Inspector tracking.
pub fn emit_component_boundary(
  id : NodeId,
  component_id : String,
  instance_path : String,
) -> Unit {
  emit_command(
    Command::MarkComponentBoundary(id~, component_id~, instance_path~),
  )
}

///|
/// Emit stable test identifier tag for deterministic queries and scripted clicks.
pub fn emit_set_test_id(id : NodeId, test_id : String) -> Unit {
  emit_command(Command::SetTestId(id~, test_id~))
}

///|
/// Emit transaction begin boundary.
pub fn emit_begin_tx(tx_id : UInt32) -> Unit {
  emit_command(Command::BeginTx(tx_id~))
}

///|
/// Emit transaction commit boundary.
pub fn emit_commit_tx(tx_id : UInt32) -> Unit {
  emit_command(Command::CommitTx(tx_id~))
}

///|
/// Stage buffered commands onto the host without committing an open transaction yet.
pub fn flush_chunk() -> Int32 {
  if bridge_state.writer.command_count() == 0U {
    return 0
  }
  let frame = bridge_state.writer.finish()
  bridge_state.writer.reset()
  match bridge_state.batch_sink {
    Some(sink) => sink(frame)
    None => transport_submit_chunk(frame)
  }
}

///|
/// Flush buffered commands to the active batch sink or target transport and commit.
pub fn flush_frame() -> Int32 {
  if bridge_state.writer.command_count() == 0U {
    return 0
  }
  let frame = bridge_state.writer.finish()
  bridge_state.writer.reset()
  match bridge_state.batch_sink {
    Some(sink) => sink(frame)
    None => transport_submit_batch(frame)
  }
}

///|
/// Return the active target transport identifier (`native`, `js`, or `wasm`).
pub fn active_transport() -> String {
  transport_name()
}
