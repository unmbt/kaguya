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
  mut width : Int32
  mut height : Int32
  mut minimized : Bool
  mut scale_factor : Double
  mut virtual_time_ms : Double
  mut frame_count : Int32
  mut last_stats : FrameStats
  mut applied_commands : Int32
  mut last_shape_misses : Int32
  mut last_wrap_misses : Int32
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
  let minimized = width <= 0 || height <= 0
  {
    arena: NodeArena::new(),
    width: if width < 0 {
      0
    } else {
      width
    },
    height: if height < 0 {
      0
    } else {
      height
    },
    minimized,
    scale_factor,
    virtual_time_ms: 0.0,
    frame_count: 0,
    last_stats: FrameStats::empty(),
    applied_commands: 0,
    last_shape_misses: 0,
    last_wrap_misses: 0,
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
/// Update the physical display scale factor (e.g. `1.25`, `1.5`, `2.0` on HiDPI displays),
/// syncing native glyph rasterization scale and invalidating layout/text caches.
pub fn HeadlessApp::set_scale_factor(
  self : HeadlessApp,
  scale_factor : Double,
) -> Unit {
  let clamped = if scale_factor < 0.5 {
    0.5
  } else if scale_factor > 4.0 {
    4.0
  } else {
    scale_factor
  }
  if self.scale_factor == clamped {
    return
  }
  self.scale_factor = clamped
  set_native_glyph_scale(Float::from_double(clamped))
  self.arena.text_cache.clear()
  if self.arena.root_slot != -1 && self.arena.alive[self.arena.root_slot] {
    self.arena.mark_dirty(
      self.arena.root_slot,
      DIRTY_TEXT | DIRTY_LAYOUT | DIRTY_PAINT | DIRTY_HIT_TEST,
    )
  }
}

///|
/// Return whether the viewport is currently minimized (`width <= 0 || height <= 0`).
pub fn HeadlessApp::is_minimized(self : HeadlessApp) -> Bool {
  self.minimized
}

///|
/// Resize the logical viewport and mark the root layout dirty (reusing Tier-1 text shaping cache).
/// Safely guards `width <= 0 || height <= 0` (window minimized) by skipping rendering without crashing.
pub fn HeadlessApp::resize(
  self : HeadlessApp,
  width : Int32,
  height : Int32,
) -> Unit {
  if width <= 0 || height <= 0 {
    self.minimized = true
    return
  }
  let was_minimized = self.minimized
  self.minimized = false
  if !was_minimized && self.width == width && self.height == height {
    return
  }
  self.width = width
  self.height = height
  if self.arena.root_slot != -1 && self.arena.alive[self.arena.root_slot] {
    self.arena.mark_dirty(
      self.arena.root_slot,
      DIRTY_LAYOUT | DIRTY_TEXT_WRAP | DIRTY_PAINT | DIRTY_HIT_TEST,
    )
  }
}

///|
/// Return hit/miss diagnostics for the engine's separated Shaping & Line-Break caches.
pub fn HeadlessApp::text_cache_stats(self : HeadlessApp) -> TextCacheStats {
  self.arena.text_cache_stats()
}

///|
/// Return the currently active IME composition state (including OS candidate box anchor rect).
pub fn HeadlessApp::ime_composition(self : HeadlessApp) -> ImeComposition? {
  self.arena.ime_composition()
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
/// Align the virtual clock to `now_ms` before processing events or reactive updates (`catch_up`).
/// Prevents idle durations (e.g., 5 seconds without animation) from spilling into the first frame's `dt`
/// when a new spring animation starts.
pub fn HeadlessApp::catch_up_clock(self : HeadlessApp, now_ms : Double) -> Unit {
  if now_ms > self.virtual_time_ms && self.arena.active_animation_count() == 0 {
    self.virtual_time_ms = now_ms
  }
}

///|
/// Step the deterministic virtual clock to monotonic timestamp `now_ms` with automatic `catch_up`:
/// when no animations were active before this frame, elapsed idle time is absorbed without jumping
/// newly started tracks (first frame samples `dt = 0.0`).
pub fn HeadlessApp::advance_to(self : HeadlessApp, now_ms : Double) -> Unit {
  let dt = if now_ms <= self.virtual_time_ms {
    0.0
  } else if self.arena.active_animation_count() == 0 {
    self.virtual_time_ms = now_ms
    0.0
  } else {
    now_ms - self.virtual_time_ms
  }
  self.advance(ms=dt)
}

///|
/// Step the deterministic virtual clock forward, advance 120Hz render-thread animations,
/// recompute full or tight-boundary layout when dirty, flush dirty subtrees, and reclaim retired nodes.
pub fn HeadlessApp::advance(self : HeadlessApp, ms~ : Double = 16.666) -> Unit {
  self.virtual_time_ms = self.virtual_time_ms + ms
  self.frame_count = self.frame_count + 1
  if self.minimized {
    let stats = FrameStats::empty()
    stats.total_applied_commands = self.applied_commands
    stats.active_animations = self.arena.active_animation_count()
    stats.idle_skipped = true
    self.last_stats = stats
    return
  }

  let pre_active = self.arena.active_animation_count()
  let pre_root_dirty = if self.arena.root_slot != -1 {
    let r = self.arena.root_slot
    self.arena.dirty_self[r] | self.arena.dirty_subtree[r]
  } else {
    DIRTY_NONE
  }
  if pre_active == 0 &&
    pre_root_dirty == DIRTY_NONE &&
    self.arena.tight_dirty.length() == 0 &&
    self.arena.retired.length() == 0 {
    let stats = FrameStats::empty()
    stats.skipped_subtrees = if self.arena.root_slot != -1 { 1 } else { 0 }
    stats.total_applied_commands = self.applied_commands
    stats.idle_skipped = true
    self.last_stats = stats
    return
  }

  let _ = self.arena.step_animations(ms)
  let mut laid_out = 0
  if self.arena.root_slot != -1 {
    let root = self.arena.root_slot
    let root_dirty = self.arena.dirty_self[root] |
      self.arena.dirty_subtree[root]
    if (root_dirty & (DIRTY_LAYOUT | DIRTY_TEXT | DIRTY_TEXT_WRAP)) !=
      DIRTY_NONE {
      self.arena.compute_layout(
        Float::from_int(self.width),
        Float::from_int(self.height),
      )
      laid_out = self.arena.last_layout_count
    } else if self.arena.tight_dirty.length() > 0 {
      laid_out = self.arena.compute_tight_layouts()
    }
  }
  let stats = self.arena.flush_dirty_tree()
  let tc = self.arena.text_cache_stats()
  let shaped_delta = tc.shaping_misses - self.last_shape_misses
  let wrapped_delta = tc.linebreak_misses - self.last_wrap_misses
  self.last_shape_misses = tc.shaping_misses
  self.last_wrap_misses = tc.linebreak_misses
  stats.nodes_laid_out = laid_out
  stats.texts_shaped = if shaped_delta > 0 { shaped_delta } else { 0 }
  stats.texts_wrapped = if wrapped_delta > 0 { wrapped_delta } else { 0 }
  stats.active_animations = self.arena.active_animation_count()
  stats.total_applied_commands = self.applied_commands
  self.last_stats = stats
  let _ = self.arena.flush_retired()
}

///|
/// Advance the virtual clock in fixed steps until all active animations settle and the tree is clean
/// (capped at `max_frames` to guarantee termination). Returns the number of frames executed.
pub fn HeadlessApp::settle(
  self : HeadlessApp,
  max_frames~ : Int32 = 240,
  step_ms~ : Double = 8.333,
) -> Int32 {
  let limit = if max_frames < 0 { 0 } else { max_frames }
  let mut frames = 0
  while frames < limit {
    let root_dirty = if self.arena.root_slot != -1 {
      let r = self.arena.root_slot
      self.arena.dirty_self[r] | self.arena.dirty_subtree[r]
    } else {
      DIRTY_NONE
    }
    if self.arena.active_animation_count() == 0 &&
      root_dirty == DIRTY_NONE &&
      self.arena.tight_dirty.length() == 0 &&
      self.arena.retired.length() == 0 {
      break
    }
    self.advance(ms=step_ms)
    frames = frames + 1
  }
  frames
}

///|
/// Return the number of currently active render-thread animation tracks.
pub fn HeadlessApp::active_animation_count(self : HeadlessApp) -> Int32 {
  self.arena.active_animation_count()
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
/// Move pointer to `(x, y)`, updating native engine `INTER_HOVER` bits (paint-only, zero layout).
/// Only invokes `event_dispatcher` if a hit node explicitly subscribed to `EventKind::PointerMove`.
pub fn HeadlessApp::pointer_move(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> Bool {
  let prev = self.arena.hovered_slot
  let next = match self.arena.hit_test_top_slot(x, y) {
    Some(s) => s
    None => -1
  }
  if prev != next {
    if prev >= 0 {
      self.arena.set_inter_state_mask(prev, INTER_HOVER, false)
    }
    self.arena.hovered_slot = next
    if next >= 0 {
      self.arena.set_inter_state_mask(next, INTER_HOVER, true)
    }
  }
  match self.arena.hit_test(x, y, @ui_protocol.EventKind::PointerMove) {
    Some(hit) => {
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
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
/// Press pointer at `(x, y)`, updating native engine `INTER_PRESSED` bits (paint-only).
/// Only invokes `event_dispatcher` if a hit node explicitly subscribed to `EventKind::PointerDown`.
pub fn HeadlessApp::pointer_down(
  self : HeadlessApp,
  x : Float,
  y : Float,
  button~ : Byte = b'\x00',
) -> Bool {
  let prev = self.arena.pressed_slot
  let next = match self.arena.hit_test_top_slot(x, y) {
    Some(s) => s
    None => -1
  }
  if prev != next {
    if prev >= 0 {
      self.arena.set_inter_state_mask(prev, INTER_PRESSED, false)
    }
    self.arena.pressed_slot = next
    if next >= 0 {
      self.arena.set_inter_state_mask(next, INTER_PRESSED, true)
    }
  }
  match self.arena.hit_test(x, y, @ui_protocol.EventKind::PointerDown) {
    Some(hit) => {
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x~,
        y~,
        local_x=hit.local_x,
        local_y=hit.local_y,
        button~,
        modifiers=b'\x00',
      )
      (self.event_dispatcher)(hit.handler_id, evt)
      true
    }
    None => false
  }
}

///|
/// Release pointer at `(x, y)`, clearing native `INTER_PRESSED` bits (paint-only).
/// Only invokes `event_dispatcher` if a hit node explicitly subscribed to `EventKind::PointerUp`.
pub fn HeadlessApp::pointer_up(
  self : HeadlessApp,
  x : Float,
  y : Float,
  button~ : Byte = b'\x00',
) -> Bool {
  if self.arena.pressed_slot >= 0 {
    self.arena.set_inter_state_mask(
      self.arena.pressed_slot,
      INTER_PRESSED,
      false,
    )
    self.arena.pressed_slot = -1
  }
  match self.arena.hit_test(x, y, @ui_protocol.EventKind::PointerUp) {
    Some(hit) => {
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x~,
        y~,
        local_x=hit.local_x,
        local_y=hit.local_y,
        button~,
        modifiers=b'\x00',
      )
      (self.event_dispatcher)(hit.handler_id, evt)
      true
    }
    None => false
  }
}

///|
/// Perform hit-testing at `(x, y)` and dispatch a `Click` event to the matched handler.
/// Updates keyboard focus and native `INTER_FOCUSED` bit on the hit node.
pub fn HeadlessApp::click(self : HeadlessApp, x : Float, y : Float) -> Bool {
  match self.arena.hit_test(x, y, @ui_protocol.EventKind::Click) {
    Some(hit) => {
      self.arena.set_focus(hit.node_id)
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
/// Update IME preedit composition text on the currently focused node and compute the exact
/// viewport `candidate_rect` where the OS IME popup should anchor.
pub fn HeadlessApp::ime_preedit(
  self : HeadlessApp,
  preedit : String,
  cursor_start~ : Int32 = 0,
  cursor_end~ : Int32 = 0,
) -> ImeComposition? {
  let slot = self.arena.focused_slot
  if slot < 0 || !self.arena.alive[slot] {
    return None
  }
  // Locate the text node representing the focused input (either self or first Text child).
  let mut text_slot = slot
  if self.arena.node_kind[slot] != @ui_protocol.NodeKind::Text {
    let mut c = self.arena.first_child[slot]
    while c != -1 {
      if self.arena.node_kind[c] == @ui_protocol.NodeKind::Text {
        text_slot = c
        break
      }
      c = self.arena.next_sibling[c]
    }
  }
  let rect = self.arena.layout_rect[text_slot]
  let content = self.arena.text_content[text_slot]
  let tstyle = self.arena.text_style[text_slot]
  let max_w : Float? = if rect.width > (0.0 : Float) {
    Some(rect.width)
  } else {
    None
  }
  let laid = self.arena.text_cache.get_or_layout(
    content + preedit,
    tstyle,
    max_w,
  )
  let base_chars = {
    let mut n = 0
    for _ in content {
      n = n + 1
    }
    n
  }
  let caret_offset = if cursor_end > 0 {
    base_chars + cursor_end
  } else {
    let mut p_len = 0
    for _ in preedit {
      p_len = p_len + 1
    }
    base_chars + p_len
  }
  let local_caret = laid.caret_rect(caret_offset)
  let candidate_rect : Rect = {
    x: rect.x + local_caret.x,
    y: rect.y + local_caret.y,
    width: local_caret.width,
    height: local_caret.height,
  }
  let comp : ImeComposition = {
    node_id: @ui_protocol.NodeId::new(self.arena.slot_to_id[slot]),
    preedit,
    cursor_start,
    cursor_end,
    candidate_rect,
  }
  self.arena.ime_composition = Some(comp)
  self.arena.mark_dirty(slot, DIRTY_PAINT)
  Some(comp)
}

///|
/// Commit an IME composition string to the focused node (`EventKind::ImeCommit`,
/// falling back to `EventKind::TextInput` if unbound) and clear preedit state.
pub fn HeadlessApp::ime_commit(self : HeadlessApp, content : String) -> Bool {
  self.arena.clear_ime_composition()
  let slot = self.arena.focused_slot
  if slot < 0 || !self.arena.alive[slot] {
    return false
  }
  match
    self.arena.event_handlers[slot].get(
      @ui_protocol.EventKind::ImeCommit.to_byte(),
    ) {
    Some(hid) => {
      let evt = @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::ImeCommit,
        content~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      true
    }
    None => self.type_text(content)
  }
}

///|
/// Cancel any active IME composition without emitting a commit event.
pub fn HeadlessApp::ime_cancel(self : HeadlessApp) -> Unit {
  self.arena.clear_ime_composition()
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
/// Build the current flat backend-agnostic `DisplayList` (suitable for GPU 2D or CPU backends).
pub fn HeadlessApp::build_display_list(self : HeadlessApp) -> Array[DisplayOp] {
  self.arena.build_display_list(
    Float::from_int(self.width),
    Float::from_int(self.height),
    overlay=self.error_overlay,
  )
}

///|
/// Build the current flat display list and rasterize it into an RGBA8 `Framebuffer`.
pub fn HeadlessApp::render_framebuffer(
  self : HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Framebuffer {
  let ops = self.build_display_list()
  rasterize_display_list(
    self.width,
    self.height,
    ops,
    bg~,
    scale_factor=self.scale_factor,
  )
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
