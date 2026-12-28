///|
/// Errors raised by deterministic headless test queries and scripted input actions.
#derive(Eq, Debug)
pub(all) suberror HeadlessError {
  TestIdNotFound(test_id~ : String)
}

///|
/// Deterministic windowless engine host with virtual clock, Flexbox layout,
/// hit-testing, scripted input injection, and offscreen PNG rasterization.
pub struct HeadlessApp {
  arena : NodeArena
  width : Int32
  height : Int32
  scale_factor : Double
  mut virtual_time_ms : Double
  mut frame_count : Int32
  mut last_stats : FrameStats
  mut applied_commands : Int32
  mut error_overlay : ErrorOverlay?
  mut event_dispatcher : (@ui_protocol.HandlerId, @ui_protocol.EventFrame) -> Unit
}

///|
/// Create a headless engine instance with explicit viewport dimensions.
pub fn HeadlessApp::new(
  width~ : Int32 = 800,
  height~ : Int32 = 600,
  scale_factor~ : Double = 1.0,
) -> HeadlessApp {
  {
    arena: NodeArena::new(),
    width,
    height,
    scale_factor,
    virtual_time_ms: 0.0,
    frame_count: 0,
    last_stats: FrameStats::empty(),
    applied_commands: 0,
    error_overlay: None,
    event_dispatcher: fn(hid, evt) {
      let _ = @ui_protocol.dispatch_event(hid, evt)
    },
  }
}

///|
/// Override the event dispatch target (e.g. routing events across V8 in Dev Host mode).
pub fn HeadlessApp::set_event_dispatcher(
  self : HeadlessApp,
  dispatcher : (@ui_protocol.HandlerId, @ui_protocol.EventFrame) -> Unit,
) -> Unit {
  self.event_dispatcher = dispatcher
}

///|
/// Access the underlying SoA retained node arena.
pub fn HeadlessApp::arena(self : HeadlessApp) -> NodeArena {
  self.arena
}

///|
/// Current deterministic virtual clock timestamp in milliseconds.
pub fn HeadlessApp::virtual_time_ms(self : HeadlessApp) -> Double {
  self.virtual_time_ms
}

///|
/// Number of frames stepped via `advance`.
pub fn HeadlessApp::frame_count(self : HeadlessApp) -> Int32 {
  self.frame_count
}

///|
/// Configured logical viewport width.
pub fn HeadlessApp::viewport_width(self : HeadlessApp) -> Int32 {
  self.width
}

///|
/// Configured logical viewport height.
pub fn HeadlessApp::viewport_height(self : HeadlessApp) -> Int32 {
  self.height
}

///|
/// Configured display scale factor.
pub fn HeadlessApp::scale_factor(self : HeadlessApp) -> Double {
  self.scale_factor
}

///|
/// Attach or clear the diagnostic `ErrorOverlay` rendered above the UI tree.
pub fn HeadlessApp::set_error_overlay(
  self : HeadlessApp,
  overlay : ErrorOverlay?,
) -> Unit {
  self.error_overlay = overlay
}

///|
/// Return the currently active `ErrorOverlay`, if any.
pub fn HeadlessApp::error_overlay(self : HeadlessApp) -> ErrorOverlay? {
  self.error_overlay
}

///|
/// Apply a single decoded command directly onto the retained arena.
pub fn HeadlessApp::apply_command(
  self : HeadlessApp,
  cmd : @ui_protocol.Command,
) -> Unit {
  self.arena.apply_command(cmd)
  self.applied_commands = self.applied_commands + 1
}

///|
/// Decode a binary protocol batch and apply every command to the retained arena.
pub fn HeadlessApp::apply_binary_batch(
  self : HeadlessApp,
  batch : Bytes,
) -> Int32 raise @ui_protocol.ProtocolError {
  let (_, cmds) = @ui_protocol.decode_batch(batch)
  for cmd in cmds {
    self.arena.apply_command(cmd)
  }
  let count = cmds.length()
  self.applied_commands = self.applied_commands + count
  count
}

///|
/// Step the deterministic virtual clock forward, recompute layout when dirty, and flush dirty subtrees.
pub fn HeadlessApp::advance(self : HeadlessApp, ms~ : Double = 16.666) -> Unit {
  self.virtual_time_ms = self.virtual_time_ms + ms
  self.frame_count = self.frame_count + 1
  if self.arena.root_slot != -1 {
    let root = self.arena.root_slot
    let root_dirty = self.arena.dirty_self[root] |
      self.arena.dirty_subtree[root]
    if (root_dirty & (DIRTY_LAYOUT | DIRTY_TEXT)) != DIRTY_NONE {
      self.arena.compute_layout(
        Float::from_int(self.width),
        Float::from_int(self.height),
      )
    }
  }
  let stats = self.arena.flush_dirty_tree()
  stats.total_applied_commands = self.applied_commands
  self.last_stats = stats
}

///|
/// Query the computed layout rectangle for a node identified by `test_id`.
pub fn HeadlessApp::query_rect(self : HeadlessApp, test_id : String) -> Rect? {
  match self.arena.slot_by_test_id(test_id) {
    Some(slot) => Some(self.arena.layout_rect[slot])
    None => None
  }
}

///|
/// Perform hit-testing at `(x, y)` and dispatch a `Click` event to the matched handler.
/// Updates keyboard focus to the hit node. Returns true if a handler was invoked.
pub fn HeadlessApp::click(self : HeadlessApp, x : Float, y : Float) -> Bool {
  match self.arena.hit_test(x, y, @ui_protocol.EventKind::Click) {
    Some(hit) => {
      self.arena.focused_slot = hit.slot
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x~,
        y~,
        local_x=hit.local_x,
        local_y=hit.local_y,
        button=b'\x00',
        modifiers=b'\x00',
      )
      (self.event_dispatcher)(hit.handler_id, evt)
      true
    }
    None => false
  }
}

///|
/// Click the center of the node identified by `test_id` and advance a frame if needed.
pub fn HeadlessApp::click_by_id(
  self : HeadlessApp,
  test_id : String,
) -> Unit raise HeadlessError {
  let rect = match self.query_rect(test_id) {
    Some(r) => r
    None => raise HeadlessError::TestIdNotFound(test_id~)
  }
  let cx = rect.x + rect.width * (0.5 : Float)
  let cy = rect.y + rect.height * (0.5 : Float)
  let _ = self.click(cx, cy)
}

///|
/// Dispatch a `TextInput` event to the currently focused node's handler.
pub fn HeadlessApp::type_text(self : HeadlessApp, content : String) -> Bool {
  let slot = self.arena.focused_slot
  if slot < 0 || !self.arena.alive[slot] {
    return false
  }
  match
    self.arena.event_handlers[slot].get(
      @ui_protocol.EventKind::TextInput.to_byte(),
    ) {
    Some(hid) => {
      let evt = @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      true
    }
    None => false
  }
}

///|
/// Dispatch a `KeyDown` event to the currently focused node's handler.
pub fn HeadlessApp::press_key(
  self : HeadlessApp,
  key_code : UInt32,
  modifiers~ : Byte = b'\x00',
  repeat~ : Bool = false,
) -> Bool {
  let slot = self.arena.focused_slot
  if slot < 0 || !self.arena.alive[slot] {
    return false
  }
  match
    self.arena.event_handlers[slot].get(
      @ui_protocol.EventKind::KeyDown.to_byte(),
    ) {
    Some(hid) => {
      let evt = @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        repeat~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      true
    }
    None => false
  }
}

///|
/// Scroll the deepest `Scroll` container at `(x, y)` by `(dx, dy)` and emit a `Scroll` event if bound.
pub fn HeadlessApp::scroll(
  self : HeadlessApp,
  x : Float,
  y : Float,
  dx : Float,
  dy : Float,
) -> Bool {
  match self.arena.hit_test_scroll_slot(x, y) {
    Some(slot) => {
      let next_x = max_f32((0.0 : Float), self.arena.scroll_x[slot] + dx)
      let next_y = max_f32((0.0 : Float), self.arena.scroll_y[slot] + dy)
      self.arena.scroll_x[slot] = next_x
      self.arena.scroll_y[slot] = next_y
      self.arena.mark_dirty(
        slot,
        DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT,
      )
      if self.arena.event_handlers[slot].get(
          @ui_protocol.EventKind::Scroll.to_byte(),
        )
        is Some(hid) {
        let evt = @ui_protocol.EventFrame::Scroll(
          dx~,
          dy~,
          scroll_x=next_x,
          scroll_y=next_y,
        )
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      }
      true
    }
    None => false
  }
}

///|
/// Build the current flat display list and rasterize it into an RGBA8 `Framebuffer`.
pub fn HeadlessApp::render_framebuffer(
  self : HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Framebuffer {
  let ops = self.arena.build_display_list(
    Float::from_int(self.width),
    Float::from_int(self.height),
    overlay=self.error_overlay,
  )
  rasterize_display_list(self.width, self.height, ops, bg~)
}

///|
/// Rasterize the current frame and encode it as deterministic RGBA PNG bytes.
pub fn HeadlessApp::render_png_bytes(
  self : HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Bytes {
  encode_png(self.render_framebuffer(bg~))
}

///|
/// Dump the current retained node hierarchy as a deterministic snapshot string.
pub fn HeadlessApp::dump_tree(self : HeadlessApp) -> String {
  self.arena.dump_tree()
}

///|
/// Return diagnostics collected during the most recent frame advance.
pub fn HeadlessApp::stats(self : HeadlessApp) -> FrameStats {
  self.last_stats
}

///|
/// Number of live nodes currently retained in the arena.
pub fn HeadlessApp::live_node_count(self : HeadlessApp) -> Int32 {
  self.arena.live_node_count()
}
