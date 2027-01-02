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
  mut last_glyph_rasterizes : Int32
  mut error_overlay : ErrorOverlay?
  mut error_overlay_handler : ((ErrorOverlayAction, ErrorOverlay) -> Unit)?
  mut inspector : InspectorConfig
  mut last_a11y_tree : A11yTreeSnapshot?
  mut pending_tasks : Int32
  mut effect_quality : @ui_protocol.EffectQuality
  vel_times : FixedArray[Double]
  vel_xs : FixedArray[Float]
  vel_ys : FixedArray[Float]
  mut vel_count : Int32
  mut vel_head : Int32
  mut hovered_wc_slot : Int32
  mut hovered_wc_gen : UInt32
  mut pressed_wc_slot : Int32
  mut pressed_wc_gen : UInt32
  mut current_cursor : @ui_protocol.CursorIcon
  desktop_mocks : HeadlessDesktopMocks
  causal_traces : Array[CausalFrameTrace]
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
  let w = if width < 0 { 0 } else { width }
  let h = if height < 0 { 0 } else { height }
  let clamped_scale = if scale_factor < 0.5 {
    0.5
  } else if scale_factor > 4.0 {
    4.0
  } else {
    scale_factor
  }
  set_native_glyph_scale(Float::from_double(clamped_scale))
  if !minimized {
    @ui_protocol.set_viewport_size(Float::from_int(w), Float::from_int(h))
  }
  let app : HeadlessApp = {
    arena: NodeArena::new(),
    width: w,
    height: h,
    minimized,
    scale_factor: clamped_scale,
    virtual_time_ms: 0.0,
    frame_count: 0,
    last_stats: FrameStats::empty(),
    applied_commands: 0,
    last_shape_misses: 0,
    last_wrap_misses: 0,
    last_glyph_rasterizes: glyph_rasterize_count(),
    error_overlay: None,
    error_overlay_handler: None,
    inspector: InspectorConfig::default(),
    last_a11y_tree: None,
    pending_tasks: 0,
    effect_quality: @ui_protocol.EffectQuality::Auto,
    vel_times: FixedArray::make(4, 0.0),
    vel_xs: FixedArray::make(4, (0.0 : Float)),
    vel_ys: FixedArray::make(4, (0.0 : Float)),
    vel_count: 0,
    vel_head: 0,
    hovered_wc_slot: -1,
    hovered_wc_gen: 0U,
    pressed_wc_slot: -1,
    pressed_wc_gen: 0U,
    current_cursor: @ui_protocol.CursorIcon::Default,
    desktop_mocks: HeadlessDesktopMocks::new(),
    causal_traces: [],
    event_dispatcher: fn(hid, evt) {
      let _ = @ui_protocol.dispatch_event(hid, evt)
    },
  }
  @ui_protocol.set_async_task_hooks(
    Some(fn() { app.begin_async_task() }),
    Some(fn() { app.end_async_task() }),
  )
  @ui_protocol.set_focus_hook(Some(fn(nid) { app.set_focus_and_notify(nid) }))
  @ui_protocol.set_scroll_to_hook(
    Some(fn(nid, x, y, smooth) {
      match app.arena.slot_of(nid) {
        Some(slot) =>
          if app.arena.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
            let (max_x, max_y) = app.arena.max_scroll_bounds_slot(slot)
            let cx = if x.to_double() < 0.0 {
              0.0
            } else if x.to_double() > max_x {
              max_x
            } else {
              x.to_double()
            }
            let cy = if y.to_double() < 0.0 {
              0.0
            } else if y.to_double() > max_y {
              max_y
            } else {
              y.to_double()
            }
            app.arena.user_scrolled_slots[slot] = true
            if max_x > 0.5 || max_y > 0.5 {
              app.arena.scrollbar_alpha[slot] = (1.0 : Float)
            }
            if smooth {
              app.arena.smooth_scroll_targets[slot] = (cx, cy)
              app.arena.mark_dirty(
                slot,
                DIRTY_SCROLL |
                DIRTY_TRANSFORM |
                DIRTY_HIT_TEST |
                DIRTY_PAINT |
                DIRTY_ANIMATION,
              )
            } else {
              app.arena.smooth_scroll_targets.remove(slot)
              let prev_x = app.arena.scroll_x[slot]
              let prev_y = app.arena.scroll_y[slot]
              app.arena.scroll_x[slot] = cx
              app.arena.scroll_y[slot] = cy
              let extra = if app.arena.has_deferred_offscreen_child(slot) {
                DIRTY_LAYOUT
              } else {
                DIRTY_NONE
              }
              app.arena.mark_dirty(
                slot,
                DIRTY_SCROLL |
                DIRTY_TRANSFORM |
                DIRTY_HIT_TEST |
                DIRTY_PAINT |
                extra,
              )
              if app.arena.event_handlers[slot].get(
                  @ui_protocol.EventKind::Scroll.to_byte(),
                )
                is Some(hid) {
                let evt = @ui_protocol.EventFrame::Scroll(
                  dx=Float::from_double(cx - prev_x),
                  dy=Float::from_double(cy - prev_y),
                  scroll_x=Float::from_double(cx),
                  scroll_y=Float::from_double(cy),
                )
                (app.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
              }
            }
          }
        None => ()
      }
    }),
  )
  @ui_protocol.set_text_hit_test_hook(
    Some(fn(nid, lx, ly) {
      match app.arena.slot_of(nid) {
        Some(slot) => {
          if app.arena.node_kind[slot] != @ui_protocol.NodeKind::Text {
            return None
          }
          let rect = app.arena.layout_rect[slot]
          let wrap_w : Float? = if rect.width > (0.0 : Float) {
            Some(rect.width)
          } else {
            None
          }
          let text_ov = app.arena.visual_style[slot].text_overflow
          let is_no_wrap = text_ov == Some(@ui_protocol.TextOverflow::Ellipsis) ||
            text_ov == Some(@ui_protocol.TextOverflow::Clip)
          let text_max_w : Float? = if is_no_wrap { None } else { wrap_w }
          let laid = app.arena.text_cache.get_or_layout(
            app.arena.text_content[slot],
            app.arena.text_style[slot],
            text_max_w,
          )
          Some(laid.hit_test_index(lx, ly))
        }
        None => None
      }
    }),
  )
  app
}

///|
fn HeadlessApp::dispatch_focus_handlers(
  self : HeadlessApp,
  slot : Int32,
  focused : Bool,
) -> Unit {
  if slot < 0 || slot >= self.arena.alive.length() || !self.arena.alive[slot] {
    return
  }
  let evt = @ui_protocol.EventFrame::Focus(focused~)
  match self.arena.focus_listeners.get(slot) {
    Some(list) if list.length() > 0 => {
      let snapshot = list.copy()
      for hid in snapshot {
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      }
    }
    _ =>
      if self.arena.event_handlers[slot].get(
          @ui_protocol.EventKind::FocusChange.to_byte(),
        )
        is Some(hid) {
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      }
  }
}

///|
fn HeadlessApp::dispatch_focus_transition(
  self : HeadlessApp,
  prev_slot : Int32,
  next_slot : Int32,
) -> Unit {
  if prev_slot == next_slot {
    return
  }
  self.dispatch_focus_handlers(prev_slot, false)
  self.dispatch_focus_handlers(next_slot, true)
}

///|
fn HeadlessApp::set_focus_and_notify(
  self : HeadlessApp,
  id : @ui_protocol.NodeId,
) -> Unit {
  let prev = self.arena.focused_slot
  self.arena.set_focus(id)
  self.dispatch_focus_transition(prev, self.arena.focused_slot)
}

///|
fn HeadlessApp::clear_focus_and_notify(self : HeadlessApp) -> Unit {
  let prev = self.arena.focused_slot
  self.arena.clear_focus()
  self.dispatch_focus_transition(prev, self.arena.focused_slot)
}

///|
/// Simulate dropping OS files onto `target` at `(x, y)` in Headless mode.
pub fn HeadlessApp::drop_files(
  self : HeadlessApp,
  target : @ui_protocol.NodeId,
  paths : Array[String],
  x~ : Float = 0.0,
  y~ : Float = 0.0,
) -> Bool {
  match self.arena.slot_of(target) {
    Some(slot) =>
      match
        self.arena.event_handlers[slot].get(
          @ui_protocol.EventKind::FileDrop.to_byte(),
        ) {
        Some(hid) => {
          (self.event_dispatcher)(
            @ui_protocol.HandlerId::new(hid),
            @ui_protocol.EventFrame::FileDrop(paths~, x~, y~),
          )
          true
        }
        None => false
      }
    None => false
  }
}

///|
/// Hit-test logical viewport point `(x, y)` (respecting overlays, z-index, transforms, and clips),
/// walk up ancestors from the topmost hit node to find the nearest `EventKind::FileDrop` handler,
/// and dispatch `EventFrame::FileDrop(paths~, x~, y~)`.
pub fn HeadlessApp::drop_files_at(
  self : HeadlessApp,
  x : Float,
  y : Float,
  paths : Array[String],
) -> Bool {
  if paths.length() == 0 {
    return false
  }
  match self.arena.hit_test_top_slot(x, y) {
    None => false
    Some(top_slot) => {
      let drop_byte = @ui_protocol.EventKind::FileDrop.to_byte()
      let mut cur = top_slot
      let mut depth = 0
      while cur >= 0 &&
            cur < self.arena.alive.length() &&
            self.arena.alive[cur] &&
            depth < 256 {
        if self.arena.event_handlers[cur].get(drop_byte) is Some(hid) {
          let evt = @ui_protocol.EventFrame::FileDrop(paths~, x~, y~)
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          return true
        }
        cur = self.arena.parent[cur]
        depth = depth + 1
      }
      false
    }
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
  @ui_protocol.set_viewport_size(
    Float::from_int(width),
    Float::from_int(height),
  )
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
/// Return true when an editable, non-read-only, visible text node currently holds keyboard focus.
pub fn HeadlessApp::has_focused_editable_text(self : HeadlessApp) -> Bool {
  self.arena.has_focused_editable_text()
}

///|
/// Advance the text caret blink phase by `dt_ms` when an editable text input is focused.
/// Returns `true` only when the caret visibility phase (`< 530ms` on / `530..1060ms` off) flips,
/// marking the focused text node paint-dirty without affecting `is_idle()` or `settle()`.
pub fn HeadlessApp::step_caret_blink(
  self : HeadlessApp,
  dt_ms : Double,
) -> Bool {
  if dt_ms <= 0.0 || !self.arena.has_focused_editable_text() {
    return false
  }
  let was_visible = self.arena.is_caret_blink_visible()
  self.arena.caret_blink_elapsed_ms = self.arena.caret_blink_elapsed_ms + dt_ms
  let now_visible = self.arena.is_caret_blink_visible()
  if now_visible != was_visible {
    let tslot = self.arena.find_focused_editable_text_slot(
      self.arena.focused_slot,
      0,
    )
    if tslot >= 0 {
      self.arena.mark_dirty(tslot, DIRTY_PAINT)
    } else if self.arena.focused_slot >= 0 {
      self.arena.mark_dirty(self.arena.focused_slot, DIRTY_PAINT)
    }
    true
  } else {
    false
  }
}

///|
/// Return true when at least one visible node has an active ambient animation
/// (such as a `VisualStyle.shimmer` skeleton wave or an ambient custom animator).
/// Does NOT affect `is_idle()` or `settle()`.
pub fn HeadlessApp::has_active_ambient_animations(self : HeadlessApp) -> Bool {
  self.arena.has_active_ambient_animations()
}

///|
/// Advance ambient visual animations by `dt_ms` (used by `NativeWindow::run_loop` at 120Hz
/// without interfering with deterministic `HeadlessApp::settle()`).
pub fn HeadlessApp::step_ambient_animations(
  self : HeadlessApp,
  dt_ms : Double,
) -> Int32 {
  self.arena.step_ambient_animations(dt_ms)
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
/// Register a callback invoked when the user activates an interactive `ErrorOverlay` action
/// (`CopyAiContext`, `RewindHealthyFrame`, or `Dismiss`).
pub fn HeadlessApp::set_error_overlay_action_handler(
  self : HeadlessApp,
  handler : ((ErrorOverlayAction, ErrorOverlay) -> Unit)?,
) -> Unit {
  self.error_overlay_handler = handler
}

///|
/// Hit-test a pointer click at `(x, y)` against the active `ErrorOverlay` action bar.
/// Automatically clears the overlay on `Dismiss` and invokes the registered action handler.
pub fn HeadlessApp::hit_test_error_overlay(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> ErrorOverlayAction? {
  match self.error_overlay {
    None => None
    Some(err) => {
      let rects = error_overlay_action_rects(
        Float::from_int(self.width),
        Float::from_int(self.height),
      )
      for entry in rects {
        let (action, r) = entry
        if x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height {
          if action == ErrorOverlayAction::Dismiss {
            self.error_overlay = None
          }
          if self.error_overlay_handler is Some(h) {
            h(action, err)
          }
          return Some(action)
        }
      }
      None
    }
  }
}

///|
/// Handle keyboard shortcuts while an `ErrorOverlay` is displayed:
/// `Escape` -> `Dismiss`, `C` -> `CopyAiContext`, `R` -> `RewindHealthyFrame`.
pub fn HeadlessApp::handle_error_overlay_key(
  self : HeadlessApp,
  key_code : UInt32,
) -> ErrorOverlayAction? {
  match self.error_overlay {
    None => None
    Some(err) => {
      let action : ErrorOverlayAction? = if key_code == @ui_protocol.KEY_ESCAPE {
        Some(ErrorOverlayAction::Dismiss)
      } else if key_code == @ui_protocol.KEY_C {
        Some(ErrorOverlayAction::CopyAiContext)
      } else if key_code == 82U {
        Some(ErrorOverlayAction::RewindHealthyFrame)
      } else {
        None
      }
      if action is Some(act) {
        if act == ErrorOverlayAction::Dismiss {
          self.error_overlay = None
        }
        if self.error_overlay_handler is Some(h) {
          h(act, err)
        }
      }
      action
    }
  }
}

///|
/// Update the live Signal & Causal Graph entries rendered inside the Dev Inspector HUD.
pub fn HeadlessApp::set_inspector_signals(
  self : HeadlessApp,
  entries : Array[InspectorSignalEntry],
) -> Unit {
  self.inspector = { ..self.inspector, signal_entries: entries.copy(), }
}

///|
/// Update the 60-frame `RewindBuffer` scrubber state rendered inside the Dev Inspector HUD.
pub fn HeadlessApp::set_inspector_rewind(
  self : HeadlessApp,
  rewind : RewindScrubberState,
) -> Unit {
  self.inspector = { ..self.inspector, rewind, }
}

///|
/// Hit-test the Dev Inspector `RewindBuffer` scrubber bar at `(x, y)` and update `active_index`.
pub fn HeadlessApp::inspector_hit_test_rewind(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> Int32? {
  let hit = inspector_hit_test_rewind_bar(
    Float::from_int(self.width),
    Float::from_int(self.height),
    self.inspector,
    x,
    y,
  )
  if hit is Some(idx) {
    self.inspector = {
      ..self.inspector,
      rewind: { ..self.inspector.rewind, active_index: idx, },
    }
  }
  hit
}

///|
/// Hit-test a live signal entry row in the Dev Inspector HUD at `(x, y)` for inline editing.
pub fn HeadlessApp::inspector_hit_test_signal(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> InspectorSignalEntry? {
  inspector_hit_test_signal_row(
    Float::from_int(self.width),
    Float::from_int(self.height),
    self.inspector,
    x,
    y,
  )
}

///|
/// Replace the active Kaguya Dev Inspector configuration.
pub fn HeadlessApp::set_inspector_config(
  self : HeadlessApp,
  config : InspectorConfig,
) -> Unit {
  self.inspector = config
}

///|
/// Return the current Kaguya Dev Inspector configuration.
pub fn HeadlessApp::inspector_config(self : HeadlessApp) -> InspectorConfig {
  self.inspector
}

///|
/// Enable or disable the built-in Kaguya Dev Inspector overlay.
pub fn HeadlessApp::set_inspector_enabled(
  self : HeadlessApp,
  enabled : Bool,
) -> Unit {
  self.inspector = { ..self.inspector, enabled, }
}

///|
/// Enable or disable Flutter-style Dev Inspector overflow hazard stripe overlays.
pub fn HeadlessApp::set_overflow_indicators(
  self : HeadlessApp,
  enabled : Bool,
) -> Unit {
  self.inspector = { ..self.inspector, show_overflow_indicators: enabled, }
}

///|
/// Toggle the built-in Kaguya Dev Inspector overlay and return its new enabled state.
pub fn HeadlessApp::toggle_inspector(self : HeadlessApp) -> Bool {
  let next = !self.inspector.enabled
  self.inspector = { ..self.inspector, enabled: next, }
  next
}

///|
/// Update the reactive dependency graph summary line displayed inside the Dev Inspector HUD.
pub fn HeadlessApp::set_inspector_reactive_summary(
  self : HeadlessApp,
  summary : String,
) -> Unit {
  self.inspector = { ..self.inspector, reactive_summary: summary, }
}

///|
/// Pick the topmost visible node at viewport point `(x, y)`, select it in the Dev Inspector,
/// and return its full `InspectedNodeInfo`.
pub fn HeadlessApp::inspect_pick(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> InspectedNodeInfo? {
  let info = self.arena.inspect_pick(x, y)
  self.inspector = {
    ..self.inspector,
    selected_node: info.map(fn(i) { i.node_id }),
  }
  info
}

///|
/// Update the Dev Inspector hover target at viewport point `(x, y)`.
pub fn HeadlessApp::inspect_hover(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> InspectedNodeInfo? {
  let info = self.arena.inspect_pick(x, y)
  self.inspector = {
    ..self.inspector,
    hovered_node: info.map(fn(i) { i.node_id }),
  }
  info
}

///|
/// Inspect a retained node directly by protocol `NodeId`.
pub fn HeadlessApp::inspect_node(
  self : HeadlessApp,
  id : @ui_protocol.NodeId,
) -> InspectedNodeInfo? {
  self.arena.inspect_node(id)
}

///|
/// Live-tweak style properties on `id` (or the currently selected Inspector node when omitted).
pub fn HeadlessApp::inspector_tweak_style(
  self : HeadlessApp,
  id? : @ui_protocol.NodeId,
  gap? : Float,
  padding? : @ui_protocol.Edge,
  radius? : Float,
  bg_color? : @ui_protocol.Color,
  border_width? : Float,
  border_color? : @ui_protocol.Color,
  opacity? : Float,
) -> Bool {
  let target = match id {
    Some(nid) => nid
    None =>
      match self.inspector.selected_node {
        Some(sid) => sid
        None => return false
      }
  }
  self.arena.tweak_node_style(
    target,
    gap?,
    padding?,
    radius?,
    bg_color?,
    border_width?,
    border_color?,
    opacity?,
  )
}

///|
/// Export a copy-pasteable MoonBit `@ui_dsl.Style::of([...])` code snippet for `id`
/// (or the currently selected Inspector node when omitted).
pub fn HeadlessApp::inspector_export_style(
  self : HeadlessApp,
  id? : @ui_protocol.NodeId,
) -> String? {
  let target = match id {
    Some(nid) => nid
    None =>
      match self.inspector.selected_node {
        Some(sid) => sid
        None => return None
      }
  }
  self.arena.export_node_style_mbt(target)
}

///|
/// Return all currently hot (recently dirtied) retained nodes for Dev Inspector heatmap diagnostics.
pub fn HeadlessApp::dirty_heatmap_entries(
  self : HeadlessApp,
) -> Array[DirtyHeatmapEntry] {
  self.arena.dirty_heatmap_entries()
}

///|
/// Run automated layout and visual accessibility auditing (text clipping, zero-size collapse,
/// sibling/overlay occlusion, and WCAG 2.1 AA contrast checks).
pub fn HeadlessApp::audit_layout(
  self : HeadlessApp,
  default_bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Array[LayoutAuditIssue] {
  self.arena.audit_layout(default_bg~)
}

///|
/// Access programmable headless desktop side-effect stubs (mock clipboard, file dialogs,
/// notifications, external URL captures, and multi-window focus simulation).
pub fn HeadlessApp::desktop_mocks(self : HeadlessApp) -> HeadlessDesktopMocks {
  self.desktop_mocks
}

///|
/// Increment the count of pending asynchronous tasks tracked for deterministic Post-Settle receipts.
pub fn HeadlessApp::begin_async_task(self : HeadlessApp) -> Unit {
  self.pending_tasks = self.pending_tasks + 1
}

///|
/// Decrement the count of pending asynchronous tasks (clamped at 0).
pub fn HeadlessApp::end_async_task(self : HeadlessApp) -> Unit {
  if self.pending_tasks > 0 {
    self.pending_tasks = self.pending_tasks - 1
  }
}

///|
/// Return the number of currently pending asynchronous tasks.
pub fn HeadlessApp::pending_tasks(self : HeadlessApp) -> Int32 {
  self.pending_tasks
}

///|
/// Return the currently highlighted node awaiting two-phase destructive confirmation, if any.
pub fn HeadlessApp::confirmation_highlight_node(
  self : HeadlessApp,
) -> @ui_protocol.NodeId? {
  let s = self.arena.confirmation_highlight_slot
  if s >= 0 && s < self.arena.alive.length() && self.arena.alive[s] {
    Some(@ui_protocol.NodeId::new(self.arena.slot_to_id[s]))
  } else {
    None
  }
}

///|
/// Build a full deterministic accessibility semantic tree snapshot for the current retained UI.
pub fn HeadlessApp::a11y_tree(self : HeadlessApp) -> A11yTreeSnapshot {
  self.arena.build_a11y_tree()
}

///|
/// Return the most recently built `A11yTreeSnapshot` from `a11y_flush_update` without rebuilding.
pub fn HeadlessApp::last_a11y_snapshot(self : HeadlessApp) -> A11yTreeSnapshot? {
  self.last_a11y_tree
}

///|
/// Compute and cache an incremental accessibility tree diff since the previous flush
/// (suitable for pushing minimal deltas to Windows UIA, Linux AT-SPI, or AccessKit adapters).
pub fn HeadlessApp::a11y_flush_update(self : HeadlessApp) -> A11yTreeUpdate {
  let next = self.arena.build_a11y_tree()
  let update = diff_a11y_trees(self.last_a11y_tree, next)
  self.last_a11y_tree = Some(next)
  update
}

///|
fn HeadlessApp::scroll_slot_into_view_if_needed(
  self : HeadlessApp,
  slot : Int32,
) -> Unit {
  if slot < 0 || slot >= self.arena.alive.length() || !self.arena.alive[slot] {
    return
  }
  let target_rect = self.arena.layout_rect[slot]
  if self.arena.layout_style[slot].position ==
    Some(@ui_protocol.PositionMode::Fixed) {
    return
  }
  let mut anc = self.arena.parent[slot]
  let mut depth = 0
  while anc != -1 &&
        anc < self.arena.alive.length() &&
        self.arena.alive[anc] &&
        depth < 256 {
    if self.arena.node_kind[anc] == @ui_protocol.NodeKind::Scroll {
      let sr = self.arena.layout_rect[anc]
      let vp_h = sr.height.to_double()
      let (_, max_y) = self.arena.max_scroll_bounds_slot(anc)
      if vp_h > 0.0 && max_y > 0.5 {
        let cur_y = self.arena.scroll_y[anc]
        let rel_top = (target_rect.y - sr.y).to_double()
        let rel_bottom = (target_rect.y + target_rect.height - sr.y).to_double()
        let margin = 12.0
        let desired_y : Double? = if rel_top < cur_y {
          let v = rel_top - margin
          Some(if v < 0.0 { 0.0 } else { v })
        } else if rel_bottom > cur_y + vp_h {
          let v = rel_bottom - vp_h + margin
          Some(if v > max_y { max_y } else { v })
        } else {
          None
        }
        if desired_y is Some(next_y) && (next_y - cur_y).abs() > 0.5 {
          let prev_y = self.arena.scroll_y[anc]
          self.arena.smooth_scroll_targets.remove(anc)
          self.arena.scroll_y[anc] = next_y
          let extra = if self.arena.has_deferred_offscreen_child(anc) {
            DIRTY_LAYOUT
          } else {
            DIRTY_NONE
          }
          self.arena.mark_dirty(
            anc,
            DIRTY_SCROLL |
            DIRTY_TRANSFORM |
            DIRTY_HIT_TEST |
            DIRTY_PAINT |
            extra,
          )
          if self.arena.event_handlers[anc].get(
              @ui_protocol.EventKind::Scroll.to_byte(),
            )
            is Some(hid) {
            let evt = @ui_protocol.EventFrame::Scroll(
              dx=0.0,
              dy=Float::from_double(next_y - prev_y),
              scroll_x=Float::from_double(self.arena.scroll_x[anc]),
              scroll_y=Float::from_double(next_y),
            )
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          }
        }
      }
    }
    if self.arena.layout_style[anc].position ==
      Some(@ui_protocol.PositionMode::Fixed) {
      break
    }
    anc = self.arena.parent[anc]
    depth = depth + 1
  }
}

///|
/// Move keyboard focus to the next focusable accessibility node (`Tab` traversal).
pub fn HeadlessApp::focus_next(self : HeadlessApp) -> @ui_protocol.NodeId? {
  let ids = self.arena.focusable_node_ids()
  if ids.length() == 0 {
    return None
  }
  let next_id = match self.arena.focused_node_id() {
    None => ids[0]
    Some(cur) => {
      let mut found = -1
      for i in 0..<ids.length() {
        if ids[i] == cur {
          found = i
          break
        }
      }
      if found < 0 || found + 1 >= ids.length() {
        ids[0]
      } else {
        ids[found + 1]
      }
    }
  }
  let was_visible = self.arena.keyboard_focus_visible
  self.arena.keyboard_focus_visible = true
  self.set_focus_and_notify(next_id)
  if self.arena.focused_slot >= 0 && self.arena.alive[self.arena.focused_slot] {
    if !was_visible {
      self.arena.mark_dirty(self.arena.focused_slot, DIRTY_PAINT)
    }
    self.scroll_slot_into_view_if_needed(self.arena.focused_slot)
  }
  Some(next_id)
}

///|
/// Move keyboard focus to the previous focusable accessibility node (`Shift+Tab` traversal).
pub fn HeadlessApp::focus_prev(self : HeadlessApp) -> @ui_protocol.NodeId? {
  let ids = self.arena.focusable_node_ids()
  if ids.length() == 0 {
    return None
  }
  let prev_id = match self.arena.focused_node_id() {
    None => ids[ids.length() - 1]
    Some(cur) => {
      let mut found = -1
      for i in 0..<ids.length() {
        if ids[i] == cur {
          found = i
          break
        }
      }
      if found <= 0 {
        ids[ids.length() - 1]
      } else {
        ids[found - 1]
      }
    }
  }
  let was_visible = self.arena.keyboard_focus_visible
  self.arena.keyboard_focus_visible = true
  self.set_focus_and_notify(prev_id)
  if self.arena.focused_slot >= 0 && self.arena.alive[self.arena.focused_slot] {
    if !was_visible {
      self.arena.mark_dirty(self.arena.focused_slot, DIRTY_PAINT)
    }
    self.scroll_slot_into_view_if_needed(self.arena.focused_slot)
  }
  Some(prev_id)
}

///|
/// Dispatch an assistive technology `A11yAction` onto the target retained node,
/// honoring `A11Y_STATE_DISABLED` and `A11Y_STATE_READ_ONLY` semantics.
pub fn HeadlessApp::dispatch_a11y_action(
  self : HeadlessApp,
  id : @ui_protocol.NodeId,
  action : @ui_protocol.A11yAction,
) -> Bool {
  let slot = match self.arena.slot_of(id) {
    Some(s) => s
    None => return false
  }
  let bits = self.arena.slot_a11y_state_bits(slot)
  let disabled = (bits & @ui_protocol.A11Y_STATE_DISABLED) != 0U ||
    (self.arena.inter_state[slot].to_int() & INTER_DISABLED.to_int()) != 0
  let read_only = (bits & @ui_protocol.A11Y_STATE_READ_ONLY) != 0U
  match action {
    @ui_protocol.A11yAction::Focus => {
      if disabled {
        return false
      }
      self.set_focus_and_notify(id)
      true
    }
    @ui_protocol.A11yAction::Blur =>
      if self.arena.focused_slot == slot {
        self.clear_focus_and_notify()
        true
      } else {
        false
      }
    @ui_protocol.A11yAction::Click => {
      if disabled {
        return false
      }
      self.set_focus_and_notify(id)
      match
        self.arena.event_handlers[slot].get(
          @ui_protocol.EventKind::Click.to_byte(),
        ) {
        Some(hid) => {
          let r = self.arena.slot_screen_rect(slot)
          let cx = r.x + r.width * (0.5 : Float)
          let cy = r.y + r.height * (0.5 : Float)
          let evt = @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            x=cx,
            y=cy,
            local_x=r.width * (0.5 : Float),
            local_y=r.height * (0.5 : Float),
            button=b'\x00',
            modifiers=b'\x00',
          )
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          true
        }
        None => false
      }
    }
    @ui_protocol.A11yAction::SetValue(value~) => {
      if disabled || read_only {
        return false
      }
      self.set_focus_and_notify(id)
      let _ = self.press_key(
        @ui_protocol.KEY_A,
        modifiers=@ui_protocol.KEY_MOD_CTRL,
      )
      if value.length() == 0 {
        self.press_key(@ui_protocol.KEY_BACKSPACE)
      } else {
        self.type_text(value)
      }
    }
    @ui_protocol.A11yAction::InsertText(text~) => {
      if disabled || read_only {
        return false
      }
      self.set_focus_and_notify(id)
      if text.length() == 0 {
        true
      } else {
        self.type_text(text)
      }
    }
    @ui_protocol.A11yAction::SetTextSelection(anchor~, focus~) => {
      let tslot = self.arena.find_editable_text_descendant(slot)
      if tslot < 0 {
        return false
      }
      let tid = @ui_protocol.NodeId::new(self.arena.slot_to_id[tslot])
      let lo = if anchor <= focus { anchor } else { focus }
      let hi = if anchor <= focus { focus } else { anchor }
      self.arena.set_text_selection(tid, focus, lo, hi)
      true
    }
    @ui_protocol.A11yAction::ScrollUp => {
      let r = self.arena.slot_screen_rect(slot)
      self.scroll(
        r.x + r.width * (0.5 : Float),
        r.y + r.height * (0.5 : Float),
        0.0,
        -64.0,
      )
    }
    @ui_protocol.A11yAction::ScrollDown => {
      let r = self.arena.slot_screen_rect(slot)
      self.scroll(
        r.x + r.width * (0.5 : Float),
        r.y + r.height * (0.5 : Float),
        0.0,
        64.0,
      )
    }
    @ui_protocol.A11yAction::ScrollToIndex(index~) =>
      if @ui_protocol.dispatch_list_scroll_to_index(id, index) {
        true
      } else {
        false
      }
    @ui_protocol.A11yAction::ScrollPage(down~) =>
      if @ui_protocol.dispatch_list_scroll_page(id, down) {
        true
      } else {
        let r = self.arena.slot_screen_rect(slot)
        let page_h = if r.height > (16.0 : Float) {
          r.height * (0.85 : Float)
        } else {
          (240.0 : Float)
        }
        let dy = if down { page_h } else { -page_h }
        self.scroll(
          r.x + r.width * (0.5 : Float),
          r.y + r.height * (0.5 : Float),
          0.0,
          dy,
        )
      }
    @ui_protocol.A11yAction::ScrollIntoView => {
      let target_rect = self.arena.layout_rect[slot]
      let mut anc = self.arena.parent[slot]
      while anc != -1 && self.arena.alive[anc] {
        if self.arena.node_kind[anc] == @ui_protocol.NodeKind::Scroll {
          let sr = self.arena.layout_rect[anc]
          let (_, max_y) = self.arena.max_scroll_bounds_slot(anc)
          let raw_y = max_f32((0.0 : Float), target_rect.y - sr.y).to_double()
          let next_y = if raw_y > max_y { max_y } else { raw_y }
          self.arena.smooth_scroll_targets.remove(anc)
          self.arena.scroll_y[anc] = next_y
          let extra = if self.arena.has_deferred_offscreen_child(anc) {
            DIRTY_LAYOUT
          } else {
            DIRTY_NONE
          }
          self.arena.mark_dirty(
            anc,
            DIRTY_SCROLL |
            DIRTY_TRANSFORM |
            DIRTY_HIT_TEST |
            DIRTY_PAINT |
            extra,
          )
          return true
        }
        anc = self.arena.parent[anc]
      }
      false
    }
    @ui_protocol.A11yAction::Expand => {
      if disabled {
        return false
      }
      let prev_expanded = (bits & @ui_protocol.A11Y_STATE_EXPANDED) != 0U
      let next_bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
      let existing = match self.arena.a11y_props.get(slot) {
        Some(p) => p
        None => @ui_protocol.A11yProps::empty()
      }
      self.arena.a11y_props[slot] = { ..existing, state_bits: Some(next_bits), }
      self.arena.mark_dirty(slot, DIRTY_PAINT)
      if !prev_expanded &&
        self.arena.event_handlers[slot].contains(
          @ui_protocol.EventKind::Click.to_byte(),
        ) {
        let _ = self.dispatch_a11y_action(id, @ui_protocol.A11yAction::Click)
      }
      true
    }
    @ui_protocol.A11yAction::Collapse => {
      if disabled {
        return false
      }
      let prev_expanded = (bits & @ui_protocol.A11Y_STATE_EXPANDED) != 0U
      let next_bits = bits & @ui_protocol.A11Y_STATE_EXPANDED.lnot()
      let existing = match self.arena.a11y_props.get(slot) {
        Some(p) => p
        None => @ui_protocol.A11yProps::empty()
      }
      self.arena.a11y_props[slot] = { ..existing, state_bits: Some(next_bits), }
      self.arena.mark_dirty(slot, DIRTY_PAINT)
      if prev_expanded &&
        self.arena.event_handlers[slot].contains(
          @ui_protocol.EventKind::Click.to_byte(),
        ) {
        let _ = self.dispatch_a11y_action(id, @ui_protocol.A11yAction::Click)
      }
      true
    }
  }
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
    if self.inspector.enabled {
      self.arena.decay_dirty_heatmap()
    }
    if @ui_protocol.has_active_frame_timers() {
      @ui_protocol.notify_frame_step(ms)
      let post_root_dirty = if self.arena.root_slot != -1 {
        let r = self.arena.root_slot
        self.arena.dirty_self[r] | self.arena.dirty_subtree[r]
      } else {
        DIRTY_NONE
      }
      if self.arena.active_animation_count() == 0 &&
        post_root_dirty == DIRTY_NONE &&
        self.arena.tight_dirty.length() == 0 &&
        self.arena.retired.length() == 0 {
        let stats = FrameStats::empty()
        stats.skipped_subtrees = if self.arena.root_slot != -1 { 1 } else { 0 }
        stats.total_applied_commands = self.applied_commands
        stats.idle_skipped = true
        self.last_stats = stats
        return
      }
    } else {
      let stats = FrameStats::empty()
      stats.skipped_subtrees = if self.arena.root_slot != -1 { 1 } else { 0 }
      stats.total_applied_commands = self.applied_commands
      stats.idle_skipped = true
      self.last_stats = stats
      return
    }
  }

  let _ = self.arena.step_animations(ms)
  if self.arena.pending_scroll_events.length() > 0 {
    let scroll_evts = self.arena.pending_scroll_events.copy()
    self.arena.pending_scroll_events.clear()
    for entry in scroll_evts {
      (self.event_dispatcher)(entry.0, entry.1)
    }
  }
  let mut laid_out = 0
  let mut had_scroll_or_transform = self.arena.smooth_scroll_targets.length() >
    0
  if self.arena.root_slot != -1 {
    let root = self.arena.root_slot
    let root_dirty = self.arena.dirty_self[root] |
      self.arena.dirty_subtree[root]
    if (root_dirty & (DIRTY_SCROLL | DIRTY_TRANSFORM)) != DIRTY_NONE {
      had_scroll_or_transform = true
    }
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
  let cur_glyphs = glyph_rasterize_count()
  let glyphs_delta = cur_glyphs - self.last_glyph_rasterizes
  self.last_shape_misses = tc.shaping_misses
  self.last_wrap_misses = tc.linebreak_misses
  self.last_glyph_rasterizes = cur_glyphs
  stats.nodes_laid_out = laid_out
  stats.texts_shaped = if shaped_delta > 0 { shaped_delta } else { 0 }
  stats.texts_wrapped = if wrapped_delta > 0 { wrapped_delta } else { 0 }
  stats.glyphs_rasterized = if glyphs_delta > 0 { glyphs_delta } else { 0 }
  stats.active_animations = self.arena.active_animation_count()
  stats.total_applied_commands = self.applied_commands
  self.last_stats = stats
  let _ = self.arena.flush_retired()
  if self.inspector.enabled {
    self.arena.decay_dirty_heatmap()
  }
  if laid_out > 0 ||
    (had_scroll_or_transform && self.arena.layout_observer_slots.length() > 0) {
    let layout_events = self.arena.collect_layout_changes()
    for entry in layout_events {
      let (hid, evt) = entry
      (self.event_dispatcher)(hid, evt)
    }
    if laid_out > 0 || layout_events.length() > 0 {
      @ui_protocol.notify_post_layout()
    }
  }
  @ui_protocol.notify_frame_step(ms)
  // If a frame-step callback mutated the retained tree (e.g. `tick_exiting_transitions`
  // calling `RemoveNode` after an exit animation finishes), immediately re-layout and
  // flush dirty flags in this same frame so removed nodes never leave a stale blank hole
  // until the next unrelated input/scroll event.
  if self.arena.root_slot != -1 {
    let root = self.arena.root_slot
    let post_dirty = self.arena.dirty_self[root] |
      self.arena.dirty_subtree[root]
    let mut post_laid_out = 0
    if (post_dirty & (DIRTY_LAYOUT | DIRTY_TEXT | DIRTY_TEXT_WRAP)) !=
      DIRTY_NONE {
      self.arena.compute_layout(
        Float::from_int(self.width),
        Float::from_int(self.height),
      )
      post_laid_out = self.arena.last_layout_count
    } else if self.arena.tight_dirty.length() > 0 {
      post_laid_out = self.arena.compute_tight_layouts()
    }
    if post_dirty != DIRTY_NONE ||
      post_laid_out > 0 ||
      self.arena.retired.length() > 0 {
      let _ = self.arena.flush_dirty_tree()
      let _ = self.arena.flush_retired()
      if post_laid_out > 0 {
        stats.nodes_laid_out = stats.nodes_laid_out + post_laid_out
        let layout_events = self.arena.collect_layout_changes()
        for entry in layout_events {
          let (hid, evt) = entry
          (self.event_dispatcher)(hid, evt)
        }
        @ui_protocol.notify_post_layout()
      }
      stats.active_animations = self.arena.active_animation_count()
      stats.total_applied_commands = self.applied_commands
      stats.idle_skipped = false
      self.last_stats = stats
    }
  }
}

///|
/// Record a causal commit trace entry for the most recently committed frame (bounded ring of 64 entries).
pub fn HeadlessApp::record_causal_trace(
  self : HeadlessApp,
  mutations : Array[CausalMutation],
  frame_ms~ : Double = 0.0,
) -> CausalFrameTrace {
  let mut total_effects = 0
  for m in mutations {
    total_effects = total_effects + m.effects_ran
  }
  let entry : CausalFrameTrace = {
    frame_index: self.frame_count,
    frame_ms,
    mutations: mutations.copy(),
    effects_ran: total_effects,
    nodes_laid_out: self.last_stats.nodes_laid_out,
    glyphs_rasterized: self.last_stats.glyphs_rasterized,
    paint_nodes: self.last_stats.paint_nodes,
  }
  if self.causal_traces.length() >= 64 {
    let _ = self.causal_traces.remove(0)
  }
  self.causal_traces.push(entry)
  entry
}

///|
/// Return the bounded ring buffer of recorded causal frame traces.
pub fn HeadlessApp::causal_traces(
  self : HeadlessApp,
) -> Array[CausalFrameTrace] {
  self.causal_traces.copy()
}

///|
/// Return the most recent causal frame trace entry, if any.
pub fn HeadlessApp::last_causal_trace(self : HeadlessApp) -> CausalFrameTrace? {
  if self.causal_traces.length() == 0 {
    None
  } else {
    Some(self.causal_traces[self.causal_traces.length() - 1])
  }
}

///|
/// Return true when the engine has zero active animations, zero dirty flags,
/// zero tight-layout dirty entries, and zero pending retired nodes.
pub fn HeadlessApp::is_idle(self : HeadlessApp) -> Bool {
  let root_dirty = if self.arena.root_slot != -1 {
    let r = self.arena.root_slot
    self.arena.dirty_self[r] | self.arena.dirty_subtree[r]
  } else {
    DIRTY_NONE
  }
  self.arena.active_animation_count() == 0 &&
  root_dirty == DIRTY_NONE &&
  self.arena.tight_dirty.length() == 0 &&
  self.arena.retired.length() == 0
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
    if self.is_idle() {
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
/// Return the live viewport screen-space `Rect` (accounting for ancestor scroll offsets
/// and transforms) of the node identified by `test_id`.
pub fn HeadlessApp::query_screen_rect(
  self : HeadlessApp,
  test_id : String,
) -> Rect? {
  match self.arena.slot_by_test_id(test_id) {
    Some(slot) => Some(self.arena.slot_screen_rect(slot))
    None => None
  }
}

///|
fn HeadlessApp::record_pointer_sample(
  self : HeadlessApp,
  x : Float,
  y : Float,
  reset~ : Bool = false,
) -> Unit {
  if reset {
    self.vel_count = 0
    self.vel_head = 0
  }
  let idx = self.vel_head
  self.vel_times[idx] = self.virtual_time_ms
  self.vel_xs[idx] = x
  self.vel_ys[idx] = y
  self.vel_head = (idx + 1) % 4
  if self.vel_count < 4 {
    self.vel_count = self.vel_count + 1
  }
}

///|
/// Compute recent gesture pointer velocity `(vx, vy)` in logical `px/s` from the 4-slot 32ms ring buffer.
pub fn HeadlessApp::pointer_velocity(self : HeadlessApp) -> (Float, Float) {
  let n = self.vel_count
  if n < 2 {
    return (0.0, 0.0)
  }
  let newest_idx = (self.vel_head + 3) % 4
  let t_end = self.vel_times[newest_idx]
  let x_end = self.vel_xs[newest_idx]
  let y_end = self.vel_ys[newest_idx]
  // Prefer oldest sample within a 32ms sliding window; fall back to oldest sample in ring.
  let mut pick_idx = (self.vel_head + 4 - n) % 4
  for k in 0..<n {
    let idx = (self.vel_head + 4 - n + k) % 4
    let age = t_end - self.vel_times[idx]
    if age <= 32.0 && age > 0.001 {
      pick_idx = idx
      break
    }
  }
  let dt_ms = t_end - self.vel_times[pick_idx]
  if dt_ms <= 0.001 {
    return (0.0, 0.0)
  }
  let dt_s = Float::from_double(dt_ms * 0.001)
  (
    (x_end - self.vel_xs[pick_idx]) / dt_s,
    (y_end - self.vel_ys[pick_idx]) / dt_s,
  )
}

///|
/// Fling a node's 2D transform toward `(to_tx, to_ty)` using the latest tracked gesture velocity
/// (or explicit `(vx, vy)` override) via analytic spring handoff.
pub fn HeadlessApp::fling_node(
  self : HeadlessApp,
  id : @ui_protocol.NodeId,
  to_tx~ : Float = 0.0,
  to_ty~ : Float = 0.0,
  vx? : Float,
  vy? : Float,
  transition~ : @ui_protocol.Transition = @ui_protocol.Transition::spring_duration(
    duration_s=0.35,
    bounce=0.18,
  ),
) -> Unit {
  let (cur_vx, cur_vy) = self.pointer_velocity()
  let eff_vx = match vx {
    Some(v) => v
    None => cur_vx
  }
  let eff_vy = match vy {
    Some(v) => v
    None => cur_vy
  }
  self.arena.apply_command(
    @ui_protocol.Command::SetTransition(
      id~,
      prop_bits=ANIM_BIT_ALL,
      transition~,
    ),
  )
  self.arena.apply_command(
    @ui_protocol.Command::SetTransformWithVelocity(
      id~,
      transform=@ui_protocol.Transform2D::translate(to_tx, to_ty),
      vx=eff_vx,
      vy=eff_vy,
      delay_ms=0.0,
    ),
  )
}

///|
fn find_window_control_ancestor(arena : NodeArena, slot : Int32) -> Int32 {
  let mut cur = slot
  while cur >= 0 && cur < arena.alive.length() && arena.alive[cur] {
    match arena.visual_style[cur].window_control {
      Some(@ui_protocol.WindowControl::Minimize)
      | Some(@ui_protocol.WindowControl::Maximize)
      | Some(@ui_protocol.WindowControl::Close) => return cur
      _ => ()
    }
    cur = arena.parent[cur]
  }
  -1
}

///|
fn HeadlessApp::is_wc_hovered(self : HeadlessApp, slot : Int32) -> Bool {
  slot >= 0 &&
  self.hovered_wc_slot == slot &&
  slot < self.arena.alive.length() &&
  self.arena.alive[slot] &&
  self.arena.generations[slot] == self.hovered_wc_gen
}

///|
fn HeadlessApp::is_wc_pressed(self : HeadlessApp, slot : Int32) -> Bool {
  slot >= 0 &&
  self.pressed_wc_slot == slot &&
  slot < self.arena.alive.length() &&
  self.arena.alive[slot] &&
  self.arena.generations[slot] == self.pressed_wc_gen
}

///|
fn HeadlessApp::animate_window_control_state(
  self : HeadlessApp,
  slot : Int32,
  hovered : Bool,
  pressed : Bool,
) -> Unit {
  if slot < 0 || slot >= self.arena.alive.length() || !self.arena.alive[slot] {
    return
  }
  let ctrl = match self.arena.visual_style[slot].window_control {
    Some(c) => c
    None => return
  }
  let (idle_c, target_c) = match ctrl {
    @ui_protocol.WindowControl::Close => {
      let idle = @ui_protocol.Color::rgba(196, 43, 28, 0.0)
      let target = if pressed {
        @ui_protocol.Color::rgba(166, 34, 22, 0.96)
      } else if hovered {
        @ui_protocol.Color::rgba(196, 43, 28, 0.96)
      } else {
        idle
      }
      (idle, target)
    }
    @ui_protocol.WindowControl::Minimize
    | @ui_protocol.WindowControl::Maximize => {
      let idle = @ui_protocol.Color::rgba(255, 255, 255, 0.0)
      let target = if pressed {
        @ui_protocol.Color::rgba(255, 255, 255, 0.06)
      } else if hovered {
        @ui_protocol.Color::rgba(255, 255, 255, 0.11)
      } else {
        idle
      }
      (idle, target)
    }
    @ui_protocol.WindowControl::None => return
  }
  let vs = self.arena.visual_style[slot]
  let cur_c = match vs.bg_color {
    Some(c) if c.a > b'\x00' => c
    _ => {
      self.arena.visual_style[slot] = { ..vs, bg_color: Some(idle_c), }
      idle_c
    }
  }
  let cfg = @ui_protocol.Transition::spring_duration(
    duration_s=0.12,
    bounce=0.0,
  )
  let gen = self.arena.generations[slot]
  let bg_r = self.arena.animations.upsert(
    slot,
    gen,
    ANIM_PROP_BG_R,
    Float::from_int(cur_c.r.to_int()),
    Float::from_int(target_c.r.to_int()),
    cfg,
  )
  let bg_g = self.arena.animations.upsert(
    slot,
    gen,
    ANIM_PROP_BG_G,
    Float::from_int(cur_c.g.to_int()),
    Float::from_int(target_c.g.to_int()),
    cfg,
  )
  let bg_b = self.arena.animations.upsert(
    slot,
    gen,
    ANIM_PROP_BG_B,
    Float::from_int(cur_c.b.to_int()),
    Float::from_int(target_c.b.to_int()),
    cfg,
  )
  let bg_a = self.arena.animations.upsert(
    slot,
    gen,
    ANIM_PROP_BG_A,
    Float::from_int(cur_c.a.to_int()),
    Float::from_int(target_c.a.to_int()),
    cfg,
  )
  let bg_spawned = bg_r || bg_g || bg_b || bg_a
  let target_scale : Float = if pressed { 0.93 } else { 1.0 }
  let tr = self.arena.transform[slot]
  let sx_spawned = self.arena.animations.upsert(
    slot,
    gen,
    ANIM_PROP_SX,
    tr.sx,
    target_scale,
    cfg,
  )
  let sy_spawned = self.arena.animations.upsert(
    slot,
    gen,
    ANIM_PROP_SY,
    tr.sy,
    target_scale,
    cfg,
  )
  let scale_spawned = sx_spawned || sy_spawned
  if scale_spawned {
    self.arena.mark_dirty(
      slot,
      DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | DIRTY_ANIMATION,
    )
  } else if bg_spawned {
    self.arena.mark_dirty(slot, DIRTY_PAINT | DIRTY_ANIMATION)
  }
}

///|
fn collect_ancestor_chain(
  arena : NodeArena,
  start_slot : Int32,
) -> Array[Int32] {
  let chain : Array[Int32] = []
  let mut cur = start_slot
  let mut depth = 0
  while cur >= 0 &&
        cur < arena.alive.length() &&
        arena.alive[cur] &&
        depth < 256 {
    chain.push(cur)
    cur = arena.parent[cur]
    depth = depth + 1
  }
  chain
}

///|
fn slot_in_chain(chain : Array[Int32], target : Int32) -> Bool {
  for s in chain {
    if s == target {
      return true
    }
  }
  false
}

///|
priv struct ScrollbarGeom {
  track_rect : Rect
  thumb_rect : Rect
  max_y : Double
}

///|
fn NodeArena::scrollbar_geometry(
  self : NodeArena,
  slot : Int32,
) -> ScrollbarGeom? {
  if slot < 0 ||
    slot >= self.alive.length() ||
    !self.alive[slot] ||
    self.node_kind[slot] != @ui_protocol.NodeKind::Scroll ||
    self.is_slot_hidden_for_hit(slot) {
    return None
  }
  let mode = self.layout_style[slot].scrollbar_mode.unwrap_or(
    @ui_protocol.ScrollbarMode::Overlay,
  )
  if mode == @ui_protocol.ScrollbarMode::Hidden {
    return None
  }
  let (_, content_h) = self.scroll_content_size_slot(slot)
  let srect = self.slot_screen_rect(slot)
  let vp_h = srect.height.to_double()
  if content_h <= vp_h + 1.0 || vp_h <= 24.0 || srect.width <= (14.0 : Float) {
    return None
  }
  let max_y = content_h - vp_h
  let ratio = vp_h / content_h
  let track_pad : Float = 4.0
  let track_h = srect.height - track_pad * (2.0 : Float)
  let raw_thumb_h = Float::from_double(track_h.to_double() * ratio)
  let thumb_h = if raw_thumb_h < (28.0 : Float) {
    (28.0 : Float)
  } else if raw_thumb_h > track_h {
    track_h
  } else {
    raw_thumb_h
  }
  let progress = if max_y > 0.0 {
    let p = self.scroll_y[slot] / max_y
    if p < 0.0 {
      0.0
    } else if p > 1.0 {
      1.0
    } else {
      p
    }
  } else {
    0.0
  }
  let thumb_y = srect.y +
    track_pad +
    Float::from_double((track_h - thumb_h).to_double() * progress)
  let is_fixed = mode == @ui_protocol.ScrollbarMode::Fixed
  let strip_w : Float = if is_fixed { 12.0 } else { 14.0 }
  let strip_x = srect.x + srect.width - strip_w
  Some({
    track_rect: {
      x: strip_x,
      y: srect.y + track_pad,
      width: strip_w,
      height: track_h,
    },
    thumb_rect: { x: strip_x, y: thumb_y, width: strip_w, height: thumb_h, },
    max_y,
  })
}

///|
fn NodeArena::hit_test_scrollbar_from_top(
  self : NodeArena,
  top : Int32,
  x : Float,
  y : Float,
) -> (Int32, ScrollbarGeom)? {
  let mut cur = top
  let mut depth = 0
  while cur >= 0 && cur < self.alive.length() && self.alive[cur] && depth < 256 {
    if self.node_kind[cur] == @ui_protocol.NodeKind::Scroll {
      if self.scrollbar_geometry(cur) is Some(geom) {
        if geom.track_rect.contains(x, y) {
          return Some((cur, geom))
        }
      }
    }
    cur = self.parent[cur]
    depth = depth + 1
  }
  None
}

///|
fn NodeArena::hit_test_scrollbar_slot(
  self : NodeArena,
  x : Float,
  y : Float,
) -> (Int32, ScrollbarGeom)? {
  match self.hit_test_top_slot(x, y) {
    Some(top) => self.hit_test_scrollbar_from_top(top, x, y)
    None => None
  }
}

///|
fn HeadlessApp::apply_scrollbar_scroll_y(
  self : HeadlessApp,
  slot : Int32,
  target_y : Double,
  max_y : Double,
) -> Unit {
  let prev_y = self.arena.scroll_y[slot]
  let clamped_y = if target_y < 0.0 {
    0.0
  } else if target_y > max_y {
    max_y
  } else {
    target_y
  }
  self.arena.scroll_y[slot] = clamped_y
  self.arena.scrollbar_alpha[slot] = (1.0 : Float)
  let extra = if self.arena.has_deferred_offscreen_child(slot) {
    DIRTY_LAYOUT
  } else {
    DIRTY_NONE
  }
  self.arena.mark_dirty(
    slot,
    DIRTY_SCROLL | DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | extra,
  )
  if self.arena.event_handlers[slot].get(
      @ui_protocol.EventKind::Scroll.to_byte(),
    )
    is Some(hid) {
    let evt = @ui_protocol.EventFrame::Scroll(
      dx=0.0,
      dy=Float::from_double(clamped_y - prev_y),
      scroll_x=Float::from_double(self.arena.scroll_x[slot]),
      scroll_y=Float::from_double(clamped_y),
    )
    (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
  }
}

///|
/// Clear all hovered ancestor states when the OS pointer exits the window viewport.
pub fn HeadlessApp::pointer_leave_window(self : HeadlessApp) -> Bool {
  self.pointer_move(-10000.0, -10000.0)
}

///|
/// Move pointer to `(x, y)`, updating native engine `INTER_HOVER` bits (paint-only, zero layout)
/// and dispatching ancestor-diffed `PointerLeave` / `PointerEnter` events.
/// Only invokes `PointerMove` handlers if a hit node explicitly subscribed to `EventKind::PointerMove`.
pub fn HeadlessApp::pointer_move(
  self : HeadlessApp,
  x : Float,
  y : Float,
  modifiers~ : Byte = b'\x00',
) -> Bool {
  self.record_pointer_sample(x, y)
  if self.arena.dragging_scrollbar_slot >= 0 {
    let dslot = self.arena.dragging_scrollbar_slot
    match self.arena.scrollbar_geometry(dslot) {
      Some(g) => {
        let usable = (g.track_rect.height - g.thumb_rect.height).to_double()
        let denom = if usable > 1.0 { usable } else { 1.0 }
        let dy_px = (y - self.arena.scrollbar_drag_start_y).to_double()
        let next_y = self.arena.scrollbar_drag_start_scroll_y +
          dy_px * g.max_y / denom
        self.apply_scrollbar_scroll_y(dslot, next_y, g.max_y)
        self.current_cursor = @ui_protocol.CursorIcon::Grabbing
        return true
      }
      None => self.arena.dragging_scrollbar_slot = -1
    }
  }
  // O(1) active pointer-capture fast path (dragging Modal, Slider, Text Selection):
  // skip all 3 full-tree hit-test walks and route directly to the captured slot!
  let cap_fast = self.arena.captured_slot
  if cap_fast >= 0 &&
    cap_fast < self.arena.alive.length() &&
    self.arena.alive[cap_fast] {
    if self.arena.event_handlers[cap_fast].get(
        @ui_protocol.EventKind::PointerMove.to_byte(),
      )
      is Some(hid) {
      let r = self.arena.slot_screen_rect(cap_fast)
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x~,
        y~,
        local_x=x - r.x,
        local_y=y - r.y,
        button=b'\x00',
        modifiers~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      if self.arena.visual_style[cap_fast].cursor is Some(cur) &&
        cur != @ui_protocol.CursorIcon::Auto {
        self.current_cursor = cur
      }
      return true
    }
  }
  let prev = self.arena.hovered_slot
  let next = match self.arena.hit_test_top_slot(x, y) {
    Some(s) => s
    None => -1
  }
  let mut sb_changed = false
  let next_sb = if next >= 0 {
    match self.arena.hit_test_scrollbar_from_top(next, x, y) {
      Some((s, _)) => s
      None => -1
    }
  } else {
    -1
  }
  let prev_sb = self.arena.hovered_scrollbar_slot
  if prev_sb != next_sb {
    if prev_sb >= 0 &&
      prev_sb < self.arena.alive.length() &&
      self.arena.alive[prev_sb] {
      self.arena.scrollbar_alpha[prev_sb] = (1.0 : Float)
      self.arena.mark_dirty(prev_sb, DIRTY_PAINT)
    }
    self.arena.hovered_scrollbar_slot = next_sb
    if next_sb >= 0 {
      self.arena.scrollbar_alpha[next_sb] = (1.0 : Float)
      self.arena.mark_dirty(next_sb, DIRTY_PAINT)
    }
    sb_changed = true
  } else if next_sb >= 0 {
    self.arena.scrollbar_alpha[next_sb] = (1.0 : Float)
  }
  let mut hover_dispatched = false
  if prev != next {
    let prev_chain = collect_ancestor_chain(self.arena, prev)
    let next_chain = collect_ancestor_chain(self.arena, next)
    self.arena.hovered_slot = next
    let leave_byte = @ui_protocol.EventKind::PointerLeave.to_byte()
    let enter_byte = @ui_protocol.EventKind::PointerEnter.to_byte()
    for s in prev_chain {
      if !slot_in_chain(next_chain, s) {
        self.arena.set_inter_state_mask(s, INTER_HOVER, false)
        if self.arena.event_handlers[s].get(leave_byte) is Some(hid) {
          let r = self.arena.slot_screen_rect(s)
          let evt = @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            x~,
            y~,
            local_x=x - r.x,
            local_y=y - r.y,
            button=b'\x00',
            modifiers=b'\x00',
          )
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          hover_dispatched = true
        }
      }
    }
    for s in next_chain {
      if !slot_in_chain(prev_chain, s) {
        self.arena.set_inter_state_mask(s, INTER_HOVER, true)
        if self.arena.event_handlers[s].get(enter_byte) is Some(hid) {
          let r = self.arena.slot_screen_rect(s)
          let evt = @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            x~,
            y~,
            local_x=x - r.x,
            local_y=y - r.y,
            button=b'\x00',
            modifiers=b'\x00',
          )
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          hover_dispatched = true
        }
      }
    }
  }
  let prev_wc_valid = self.hovered_wc_slot >= 0 &&
    self.hovered_wc_slot < self.arena.alive.length() &&
    self.arena.alive[self.hovered_wc_slot] &&
    self.arena.generations[self.hovered_wc_slot] == self.hovered_wc_gen
  let prev_wc = if prev_wc_valid { self.hovered_wc_slot } else { -1 }
  let next_wc = find_window_control_ancestor(self.arena, next)
  if prev_wc != next_wc {
    if prev_wc >= 0 {
      if prev_wc != next {
        self.arena.set_inter_state_mask(prev_wc, INTER_HOVER, false)
      }
      self.hovered_wc_slot = -1
      self.hovered_wc_gen = 0U
      self.animate_window_control_state(
        prev_wc,
        false,
        self.is_wc_pressed(prev_wc),
      )
    }
    self.hovered_wc_slot = next_wc
    self.hovered_wc_gen = if next_wc >= 0 {
      self.arena.generations[next_wc]
    } else {
      0U
    }
    if next_wc >= 0 {
      self.arena.set_inter_state_mask(next_wc, INTER_HOVER, true)
      self.animate_window_control_state(
        next_wc,
        true,
        self.is_wc_pressed(next_wc),
      )
    }
  } else if next_wc >= 0 {
    self.arena.set_inter_state_mask(next_wc, INTER_HOVER, true)
  }
  let cap = self.arena.captured_slot
  let mut handled = false
  if cap >= 0 && cap < self.arena.alive.length() && self.arena.alive[cap] {
    if self.arena.event_handlers[cap].get(
        @ui_protocol.EventKind::PointerMove.to_byte(),
      )
      is Some(hid) {
      let r = self.arena.slot_screen_rect(cap)
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x~,
        y~,
        local_x=x - r.x,
        local_y=y - r.y,
        button=b'\x00',
        modifiers~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      handled = true
    }
  }
  if !handled && self.arena.pointer_move_handlers > 0 {
    match self.arena.hit_test(x, y, @ui_protocol.EventKind::PointerMove) {
      Some(hit) => {
        let evt = @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          x~,
          y~,
          local_x=hit.local_x,
          local_y=hit.local_y,
          button=b'\x00',
          modifiers~,
        )
        (self.event_dispatcher)(hit.handler_id, evt)
        handled = true
      }
      None => ()
    }
  }
  self.current_cursor = if next_sb >= 0 {
    @ui_protocol.CursorIcon::Pointer
  } else if !hover_dispatched && !handled {
    if cap >= 0 && cap < self.arena.alive.length() && self.arena.alive[cap] {
      self.arena.cursor_for_slot_chain(cap, true)
    } else if next >= 0 {
      self.arena.cursor_for_slot_chain(next, false)
    } else {
      @ui_protocol.CursorIcon::Default
    }
  } else {
    self.arena.resolve_cursor_at(x, y)
  }
  handled || hover_dispatched || sb_changed
}

///|
/// Press pointer at `(x, y)`, updating native engine `INTER_PRESSED` bits (paint-only)
/// and establishing pointer capture on the matching `PointerDown` handler so drag moves
/// continue tracking even if the cursor leaves the control's bounding box.
pub fn HeadlessApp::pointer_down(
  self : HeadlessApp,
  x : Float,
  y : Float,
  button~ : Byte = b'\x00',
  modifiers~ : Byte = b'\x00',
) -> Bool {
  if self.arena.keyboard_focus_visible {
    self.arena.keyboard_focus_visible = false
    if self.arena.focused_slot >= 0 &&
      self.arena.focused_slot < self.arena.alive.length() &&
      self.arena.alive[self.arena.focused_slot] {
      self.arena.mark_dirty(self.arena.focused_slot, DIRTY_PAINT)
    }
  }
  self.record_pointer_sample(x, y, reset=true)
  if button == b'\x00' {
    if self.arena.hit_test_scrollbar_slot(x, y) is Some((sb_slot, g)) {
      self.arena.smooth_scroll_targets.remove(sb_slot)
      self.arena.user_scrolled_slots[sb_slot] = true
      self.arena.hovered_scrollbar_slot = sb_slot
      self.arena.scrollbar_alpha[sb_slot] = (1.0 : Float)
      let on_thumb = y >= g.thumb_rect.y &&
        y <= g.thumb_rect.y + g.thumb_rect.height
      if !on_thumb {
        let usable = (g.track_rect.height - g.thumb_rect.height).to_double()
        let denom = if usable > 1.0 { usable } else { 1.0 }
        let raw_top = (y - g.track_rect.y - g.thumb_rect.height * (0.5 : Float)).to_double()
        let clamped_top = if raw_top < 0.0 {
          0.0
        } else if raw_top > denom {
          denom
        } else {
          raw_top
        }
        let target_y = clamped_top / denom * g.max_y
        self.apply_scrollbar_scroll_y(sb_slot, target_y, g.max_y)
      }
      self.arena.dragging_scrollbar_slot = sb_slot
      self.arena.scrollbar_drag_start_y = y
      self.arena.scrollbar_drag_start_scroll_y = self.arena.scroll_y[sb_slot]
      self.arena.mark_dirty(sb_slot, DIRTY_PAINT)
      self.current_cursor = @ui_protocol.CursorIcon::Grabbing
      return true
    }
  }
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
  let prev_wc_valid = self.pressed_wc_slot >= 0 &&
    self.pressed_wc_slot < self.arena.alive.length() &&
    self.arena.alive[self.pressed_wc_slot] &&
    self.arena.generations[self.pressed_wc_slot] == self.pressed_wc_gen
  let prev_wc = if prev_wc_valid { self.pressed_wc_slot } else { -1 }
  let next_wc = find_window_control_ancestor(self.arena, next)
  if prev_wc != next_wc {
    if prev_wc >= 0 {
      if prev_wc != next {
        self.arena.set_inter_state_mask(prev_wc, INTER_PRESSED, false)
      }
      self.pressed_wc_slot = -1
      self.pressed_wc_gen = 0U
      self.animate_window_control_state(
        prev_wc,
        self.is_wc_hovered(prev_wc),
        false,
      )
    }
    self.pressed_wc_slot = next_wc
    self.pressed_wc_gen = if next_wc >= 0 {
      self.arena.generations[next_wc]
    } else {
      0U
    }
    if next_wc >= 0 {
      self.arena.set_inter_state_mask(next_wc, INTER_PRESSED, true)
      self.animate_window_control_state(
        next_wc,
        self.is_wc_hovered(next_wc),
        true,
      )
    }
  } else if next_wc >= 0 {
    self.arena.set_inter_state_mask(next_wc, INTER_PRESSED, true)
  }
  let handled = match
    self.arena.hit_test(x, y, @ui_protocol.EventKind::PointerDown) {
    Some(hit) => {
      self.arena.captured_slot = hit.slot
      self.set_focus_and_notify(hit.node_id)
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x~,
        y~,
        local_x=hit.local_x,
        local_y=hit.local_y,
        button~,
        modifiers~,
      )
      (self.event_dispatcher)(hit.handler_id, evt)
      true
    }
    None => {
      self.arena.captured_slot = -1
      false
    }
  }
  self.current_cursor = self.arena.resolve_cursor_at(x, y)
  handled
}

///|
/// Release pointer at `(x, y)`, clearing native `INTER_PRESSED` bits and releasing
/// any active pointer capture (routing `PointerUp` to the captured node first).
pub fn HeadlessApp::pointer_up(
  self : HeadlessApp,
  x : Float,
  y : Float,
  button~ : Byte = b'\x00',
  modifiers~ : Byte = b'\x00',
) -> Bool {
  self.record_pointer_sample(x, y)
  if self.arena.dragging_scrollbar_slot >= 0 {
    let dslot = self.arena.dragging_scrollbar_slot
    self.arena.dragging_scrollbar_slot = -1
    if dslot < self.arena.alive.length() && self.arena.alive[dslot] {
      self.arena.scrollbar_alpha[dslot] = (1.0 : Float)
      self.arena.mark_dirty(dslot, DIRTY_PAINT)
    }
    self.current_cursor = match self.arena.hit_test_scrollbar_slot(x, y) {
      Some(_) => @ui_protocol.CursorIcon::Pointer
      None => self.arena.resolve_cursor_at(x, y)
    }
    return true
  }
  if self.arena.pressed_slot >= 0 {
    self.arena.set_inter_state_mask(
      self.arena.pressed_slot,
      INTER_PRESSED,
      false,
    )
    self.arena.pressed_slot = -1
  }
  if self.pressed_wc_slot >= 0 {
    let prev_wc = self.pressed_wc_slot
    let prev_gen = self.pressed_wc_gen
    self.pressed_wc_slot = -1
    self.pressed_wc_gen = 0U
    if prev_wc < self.arena.alive.length() &&
      self.arena.alive[prev_wc] &&
      self.arena.generations[prev_wc] == prev_gen {
      self.arena.set_inter_state_mask(prev_wc, INTER_PRESSED, false)
      self.animate_window_control_state(
        prev_wc,
        self.is_wc_hovered(prev_wc),
        false,
      )
    }
  }
  let cap = self.arena.captured_slot
  self.arena.captured_slot = -1
  let mut handled = false
  if cap >= 0 && cap < self.arena.alive.length() && self.arena.alive[cap] {
    if self.arena.event_handlers[cap].get(
        @ui_protocol.EventKind::PointerUp.to_byte(),
      )
      is Some(hid) {
      let r = self.arena.slot_screen_rect(cap)
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x~,
        y~,
        local_x=x - r.x,
        local_y=y - r.y,
        button~,
        modifiers~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      handled = true
      if button == b'\x00' &&
        x >= r.x &&
        x <= r.x + r.width &&
        y >= r.y &&
        y <= r.y + r.height {
        self.dispatch_ancestor_trigger_clicks(cap, x, y, button, modifiers)
      }
    }
  }
  if !handled {
    match self.arena.hit_test(x, y, @ui_protocol.EventKind::PointerUp) {
      Some(hit) => {
        let evt = @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          x~,
          y~,
          local_x=hit.local_x,
          local_y=hit.local_y,
          button~,
          modifiers~,
        )
        (self.event_dispatcher)(hit.handler_id, evt)
        handled = true
      }
      None => ()
    }
  }
  self.current_cursor = self.arena.resolve_cursor_at(x, y)
  handled
}

///|
/// Return the most recently resolved OS pointer cursor icon from pointer interactions.
pub fn HeadlessApp::resolved_cursor(
  self : HeadlessApp,
) -> @ui_protocol.CursorIcon {
  self.current_cursor
}

///|
/// Query the resolved OS pointer cursor icon at logical viewport coordinates `(x, y)`.
pub fn HeadlessApp::cursor_at(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> @ui_protocol.CursorIcon {
  self.arena.resolve_cursor_at(x, y)
}

///|
/// Propagate a completed click on `start_slot` up to enclosing pure-`Click` trigger
/// wrappers (such as `headless_floating_popover`, `popconfirm`, `dropdown`, or custom
/// user trigger containers wrapping a `button`), while stopping at `PositionMode::Fixed`
/// overlay / `Dialog` boundaries and skipping `PointerDown`/`TextInput` containers so
/// modal backdrops and text inputs are never accidentally triggered.
fn HeadlessApp::dispatch_ancestor_trigger_clicks(
  self : HeadlessApp,
  start_slot : Int32,
  x : Float,
  y : Float,
  button : Byte,
  modifiers : Byte,
) -> Unit {
  if start_slot < 0 ||
    start_slot >= self.arena.alive.length() ||
    !self.arena.alive[start_slot] {
    return
  }
  let click_byte = @ui_protocol.EventKind::Click.to_byte()
  let down_byte = @ui_protocol.EventKind::PointerDown.to_byte()
  let mut cur = self.arena.parent[start_slot]
  let mut depth = 0
  while cur >= 0 &&
        cur < self.arena.alive.length() &&
        self.arena.alive[cur] &&
        depth < 64 {
    if self.arena.layout_style[cur].position ==
      Some(@ui_protocol.PositionMode::Fixed) {
      break
    }
    if self.arena.a11y_props.get(cur) is Some(props) {
      match props.role {
        Some(@ui_protocol.A11yRole::Dialog) => break
        Some(@ui_protocol.A11yRole::TextInput)
        | Some(@ui_protocol.A11yRole::MultilineTextInput) => {
          cur = self.arena.parent[cur]
          depth = depth + 1
          continue
        }
        _ => ()
      }
    }
    if self.arena.event_handlers[cur].get(click_byte) is Some(hid) &&
      !self.arena.event_handlers[cur].contains(down_byte) {
      let r = self.arena.slot_screen_rect(cur)
      let evt = @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x~,
        y~,
        local_x=x - r.x,
        local_y=y - r.y,
        button~,
        modifiers~,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      return
    }
    cur = self.arena.parent[cur]
    depth = depth + 1
  }
}

///|
/// Perform hit-testing at `(x, y)` and dispatch a `Click` event to the matched handler.
/// Updates keyboard focus and native `INTER_FOCUSED` bit on the hit node.
pub fn HeadlessApp::click(self : HeadlessApp, x : Float, y : Float) -> Bool {
  if self.arena.keyboard_focus_visible {
    self.arena.keyboard_focus_visible = false
    if self.arena.focused_slot >= 0 &&
      self.arena.focused_slot < self.arena.alive.length() &&
      self.arena.alive[self.arena.focused_slot] {
      self.arena.mark_dirty(self.arena.focused_slot, DIRTY_PAINT)
    }
  }
  match self.arena.hit_test(x, y, @ui_protocol.EventKind::Click) {
    Some(hit) => {
      self.set_focus_and_notify(hit.node_id)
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
      if self.arena.slot_of(hit.node_id) is Some(hit_slot) {
        self.dispatch_ancestor_trigger_clicks(hit_slot, x, y, b'\x00', b'\x00')
      }
      true
    }
    None => {
      self.clear_focus_and_notify()
      false
    }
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
/// Dispatch a `TextInput` event to the focused node, bubbling up ancestors if the focused
/// node does not accept text input directly, and falling back to the topmost active overlay.
pub fn HeadlessApp::type_text(self : HeadlessApp, content : String) -> Bool {
  let text_byte = @ui_protocol.EventKind::TextInput.to_byte()
  let evt = @ui_protocol.EventFrame::Text(
    kind=@ui_protocol.EventKind::TextInput,
    content~,
  )
  let slot = self.arena.focused_slot
  if slot >= 0 &&
    slot < self.arena.alive.length() &&
    self.arena.alive[slot] &&
    !self.arena.is_slot_effectively_hidden(slot) {
    let mut cur = slot
    let mut depth = 0
    while cur >= 0 &&
          cur < self.arena.alive.length() &&
          self.arena.alive[cur] &&
          depth < 256 {
      if self.arena.event_handlers[cur].get(text_byte) is Some(hid) {
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
        return true
      }
      cur = self.arena.parent[cur]
      depth = depth + 1
    }
  }
  match self.arena.find_topmost_active_key_overlay() {
    Some((overlay_root, overlay_handler_slot)) => {
      if overlay_handler_slot >= 0 &&
        overlay_handler_slot < self.arena.alive.length() &&
        self.arena.alive[overlay_handler_slot] {
        if self.arena.event_handlers[overlay_handler_slot].get(text_byte)
          is Some(hid) {
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          return true
        }
      }
      if overlay_root >= 0 &&
        overlay_root < self.arena.alive.length() &&
        self.arena.alive[overlay_root] {
        if self.arena.event_handlers[overlay_root].get(text_byte) is Some(hid) {
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
/// Compute the screen-space caret/anchor rectangle for the currently focused
/// editable text node (or active IME composition), used by native OS window
/// backends to anchor the IME candidate popup cleanly below the caret.
pub fn HeadlessApp::focused_ime_anchor_rect(self : HeadlessApp) -> Rect? {
  if self.arena.ime_composition is Some(comp) {
    return Some(comp.candidate_rect)
  }
  let slot = self.arena.focused_slot
  if slot < 0 ||
    slot >= self.arena.alive.length() ||
    !self.arena.alive[slot] ||
    self.arena.is_slot_effectively_hidden(slot) {
    return None
  }
  if (self.arena.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_READ_ONLY) !=
    0U {
    return None
  }
  let text_slot = self.arena.find_ime_text_slot(slot)
  if text_slot < 0 ||
    text_slot >= self.arena.alive.length() ||
    !self.arena.alive[text_slot] ||
    self.arena.node_kind[text_slot] != @ui_protocol.NodeKind::Text ||
    (self.arena.node_flags[text_slot] & NODE_FLAG_EDITABLE_TEXT) == 0U {
    return None
  }
  if (
      self.arena.slot_a11y_state_bits(text_slot) &
      @ui_protocol.A11Y_STATE_READ_ONLY
    ) !=
    0U {
    return None
  }
  let rect = self.arena.slot_screen_rect(text_slot)
  let tstyle = self.arena.text_style[text_slot]
  let is_placeholder = self.arena.is_ime_placeholder_slot(slot, text_slot)
  let content = if is_placeholder {
    ""
  } else {
    self.arena.text_content[text_slot]
  }
  let text_ov = self.arena.visual_style[text_slot].text_overflow
  let max_w : Float? = if text_ov == Some(@ui_protocol.TextOverflow::Clip) ||
    text_ov == Some(@ui_protocol.TextOverflow::Ellipsis) {
    None
  } else if rect.width > (0.0 : Float) {
    Some(rect.width)
  } else {
    None
  }
  let laid = self.arena.text_cache.get_or_layout(content, tstyle, max_w)
  let caret_idx = if is_placeholder {
    0
  } else {
    self.arena.caret_pos[text_slot]
  }
  let local_caret = laid.caret_rect(caret_idx)
  Some({
    x: rect.x + local_caret.x,
    y: rect.y + local_caret.y,
    width: local_caret.width,
    height: local_caret.height,
  })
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
  if preedit.is_empty() {
    self.arena.clear_ime_composition()
    return None
  }
  let slot = self.arena.focused_slot
  if slot < 0 ||
    slot >= self.arena.alive.length() ||
    !self.arena.alive[slot] ||
    self.arena.is_slot_effectively_hidden(slot) {
    return None
  }
  if (self.arena.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_READ_ONLY) !=
    0U {
    return None
  }
  let text_slot = self.arena.find_ime_text_slot(slot)
  if text_slot >= 0 &&
    text_slot < self.arena.alive.length() &&
    self.arena.alive[text_slot] &&
    (
      self.arena.slot_a11y_state_bits(text_slot) &
      @ui_protocol.A11Y_STATE_READ_ONLY
    ) !=
    0U {
    return None
  }
  let rect = self.arena.slot_screen_rect(text_slot)
  let tstyle = self.arena.text_style[text_slot]
  let text_ov = self.arena.visual_style[text_slot].text_overflow
  let parent_slot = self.arena.parent[text_slot]
  let max_w : Float? = if text_ov == Some(@ui_protocol.TextOverflow::Clip) ||
    text_ov == Some(@ui_protocol.TextOverflow::Ellipsis) {
    None
  } else {
    let container_w = if parent_slot >= 0 && self.arena.alive[parent_slot] {
      let pw = self.arena.layout_rect[parent_slot].width
      if pw > rect.width {
        pw
      } else {
        rect.width
      }
    } else {
      rect.width
    }
    if container_w > (0.0 : Float) {
      Some(container_w)
    } else {
      None
    }
  }
  let (merged, _pre_lo, _pre_hi, caret_offset, _is_ph) = self.arena.splice_ime_preedit(
    slot, text_slot, preedit, cursor_end,
  )
  let laid = self.arena.text_cache.get_or_layout(merged, tstyle, max_w)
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
  if text_slot >= 0 && text_slot != slot {
    self.arena.mark_dirty(text_slot, DIRTY_PAINT)
  }
  Some(comp)
}

///|
/// Commit an IME composition string to the focused node (`EventKind::ImeCommit`,
/// falling back to `EventKind::TextInput` at each ancestor level and then to the
/// topmost active overlay) and clear preedit state.
pub fn HeadlessApp::ime_commit(self : HeadlessApp, content : String) -> Bool {
  self.arena.clear_ime_composition()
  let ime_byte = @ui_protocol.EventKind::ImeCommit.to_byte()
  let text_byte = @ui_protocol.EventKind::TextInput.to_byte()
  let slot = self.arena.focused_slot
  if slot >= 0 &&
    slot < self.arena.alive.length() &&
    self.arena.alive[slot] &&
    !self.arena.is_slot_effectively_hidden(slot) {
    let mut cur = slot
    let mut depth = 0
    while cur >= 0 &&
          cur < self.arena.alive.length() &&
          self.arena.alive[cur] &&
          depth < 256 {
      if self.arena.event_handlers[cur].get(ime_byte) is Some(hid) {
        let evt = @ui_protocol.EventFrame::Text(
          kind=@ui_protocol.EventKind::ImeCommit,
          content~,
        )
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
        return true
      }
      if self.arena.event_handlers[cur].get(text_byte) is Some(hid) {
        let evt = @ui_protocol.EventFrame::Text(
          kind=@ui_protocol.EventKind::TextInput,
          content~,
        )
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
        return true
      }
      cur = self.arena.parent[cur]
      depth = depth + 1
    }
  }
  match self.arena.find_topmost_active_key_overlay() {
    Some((overlay_root, overlay_handler_slot)) => {
      for target in [overlay_handler_slot, overlay_root] {
        if target >= 0 &&
          target < self.arena.alive.length() &&
          self.arena.alive[target] {
          if self.arena.event_handlers[target].get(ime_byte) is Some(hid) {
            let evt = @ui_protocol.EventFrame::Text(
              kind=@ui_protocol.EventKind::ImeCommit,
              content~,
            )
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            return true
          }
          if self.arena.event_handlers[target].get(text_byte) is Some(hid) {
            let evt = @ui_protocol.EventFrame::Text(
              kind=@ui_protocol.EventKind::TextInput,
              content~,
            )
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            return true
          }
        }
      }
      false
    }
    None => false
  }
}

///|
/// Cancel any active IME composition without emitting a commit event.
pub fn HeadlessApp::ime_cancel(self : HeadlessApp) -> Unit {
  self.arena.clear_ime_composition()
}

///|
/// Dispatch a `KeyDown` event, handling `Tab`/`Shift+Tab` form focus traversal,
/// topmost overlay `Escape` dismissal with ancestor bubbling, and normal key bubbling.
pub fn HeadlessApp::press_key(
  self : HeadlessApp,
  key_code : UInt32,
  modifiers~ : Byte = b'\x00',
  repeat~ : Bool = false,
) -> Bool {
  let key_down_byte = @ui_protocol.EventKind::KeyDown.to_byte()
  if key_code == @ui_protocol.KEY_TAB {
    let mods_i = modifiers.to_int()
    let has_ctrl_or_alt = (mods_i & @ui_protocol.KEY_MOD_CTRL.to_int()) != 0 ||
      (mods_i & @ui_protocol.KEY_MOD_ALT.to_int()) != 0
    let has_shift = (mods_i & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0
    let slot = self.arena.focused_slot
    if !has_ctrl_or_alt &&
      !has_shift &&
      slot >= 0 &&
      slot < self.arena.alive.length() &&
      self.arena.alive[slot] &&
      !self.arena.is_slot_effectively_hidden(slot) {
      let is_read_only = (
          self.arena.slot_a11y_state_bits(slot) &
          @ui_protocol.A11Y_STATE_READ_ONLY
        ) !=
        0U
      let role = self.arena.resolve_slot_a11y_role(
        slot,
        slot == self.arena.root_slot,
      )
      if !is_read_only && role == @ui_protocol.A11yRole::MultilineTextInput {
        if self.arena.event_handlers[slot].get(key_down_byte) is Some(hid) {
          let evt = @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            modifiers~,
            repeat~,
          )
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          return true
        }
      }
    }
    let moved = if has_shift { self.focus_prev() } else { self.focus_next() }
    return moved is Some(_)
  }
  if key_code == @ui_protocol.KEY_ESCAPE {
    let evt = @ui_protocol.EventFrame::Key(
      kind=@ui_protocol.EventKind::KeyDown,
      key_code~,
      modifiers~,
      repeat~,
    )
    let fslot = self.arena.focused_slot
    match self.arena.find_topmost_active_key_overlay() {
      Some((overlay_root, overlay_handler_slot)) => {
        let focus_inside = fslot >= 0 &&
          fslot < self.arena.alive.length() &&
          self.arena.alive[fslot] &&
          self.arena.slot_is_descendant_of(fslot, overlay_root)
        if !focus_inside {
          if self.arena.event_handlers[overlay_handler_slot].get(key_down_byte)
            is Some(hid) {
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            return true
          }
          return false
        }
        let mut dispatched = false
        let mut cur = fslot
        let mut depth = 0
        while cur >= 0 &&
              cur < self.arena.alive.length() &&
              self.arena.alive[cur] &&
              depth < 256 {
          if !self.arena.alive[overlay_root] ||
            self.arena.slot_active_opacity(overlay_root) <= (0.05 : Float) {
            break
          }
          if self.arena.event_handlers[cur].get(key_down_byte) is Some(hid) {
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            dispatched = true
            if !self.arena.alive[overlay_root] ||
              self.arena.slot_active_opacity(overlay_root) <= (0.05 : Float) {
              break
            }
            if cur == overlay_root || cur == overlay_handler_slot {
              break
            }
            let cur_role = self.arena.resolve_slot_a11y_role(
              cur,
              cur == self.arena.root_slot,
            )
            if cur_role == @ui_protocol.A11yRole::Dialog ||
              cur_role == @ui_protocol.A11yRole::Alert {
              break
            }
          }
          if cur == overlay_root {
            break
          }
          cur = self.arena.parent[cur]
          depth = depth + 1
        }
        if !dispatched &&
          self.arena.alive[overlay_root] &&
          self.arena.slot_active_opacity(overlay_root) > (0.05 : Float) &&
          self.arena.alive[overlay_handler_slot] {
          if self.arena.event_handlers[overlay_handler_slot].get(key_down_byte)
            is Some(hid) {
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            dispatched = true
          }
        }
        return dispatched
      }
      None => {
        if fslot < 0 || self.arena.is_slot_effectively_hidden(fslot) {
          let rslot = self.arena.root_slot
          if rslot >= 0 &&
            rslot < self.arena.alive.length() &&
            self.arena.alive[rslot] &&
            !self.arena.is_slot_effectively_hidden(rslot) {
            if self.arena.event_handlers[rslot].get(key_down_byte) is Some(hid) {
              (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
              return true
            }
          }
          return false
        }
        let mut dispatched = false
        let mut cur = fslot
        let mut depth = 0
        while cur >= 0 &&
              cur < self.arena.alive.length() &&
              self.arena.alive[cur] &&
              depth < 256 {
          if self.arena.event_handlers[cur].get(key_down_byte) is Some(hid) {
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            dispatched = true
            if !self.arena.alive[cur] ||
              self.arena.slot_active_opacity(cur) <= (0.05 : Float) {
              break
            }
            let cur_role = self.arena.resolve_slot_a11y_role(
              cur,
              cur == self.arena.root_slot,
            )
            if cur != fslot ||
              cur_role == @ui_protocol.A11yRole::Dialog ||
              cur_role == @ui_protocol.A11yRole::Alert {
              break
            }
          }
          cur = self.arena.parent[cur]
          depth = depth + 1
        }
        return dispatched
      }
    }
  }
  let evt = @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code~,
    modifiers~,
    repeat~,
  )
  let mods_i = modifiers.to_int()
  let has_ctrl_or_meta = (mods_i & @ui_protocol.KEY_MOD_CTRL.to_int()) != 0 ||
    (mods_i & @ui_protocol.KEY_MOD_META.to_int()) != 0
  let fslot = self.arena.focused_slot
  let mut dispatched = false
  let mut dispatched_slot : Int32 = -1
  if fslot >= 0 &&
    fslot < self.arena.alive.length() &&
    self.arena.alive[fslot] &&
    !self.arena.is_slot_effectively_hidden(fslot) {
    let mut cur = fslot
    let mut depth = 0
    while cur >= 0 &&
          cur < self.arena.alive.length() &&
          self.arena.alive[cur] &&
          depth < 256 {
      if self.arena.event_handlers[cur].get(key_down_byte) is Some(hid) {
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
        dispatched = true
        dispatched_slot = cur
        break
      }
      cur = self.arena.parent[cur]
      depth = depth + 1
    }
  } else {
    // Nothing focused (or focused node hidden): route to topmost active overlay first, else root.
    match self.arena.find_topmost_active_key_overlay() {
      Some((_, overlay_handler_slot)) =>
        if overlay_handler_slot >= 0 &&
          overlay_handler_slot < self.arena.alive.length() &&
          self.arena.alive[overlay_handler_slot] {
          if self.arena.event_handlers[overlay_handler_slot].get(key_down_byte)
            is Some(hid) {
            (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
            dispatched = true
            dispatched_slot = overlay_handler_slot
          }
        }
      None => ()
    }
    if !dispatched {
      let rslot = self.arena.root_slot
      if rslot >= 0 &&
        rslot < self.arena.alive.length() &&
        self.arena.alive[rslot] &&
        !self.arena.is_slot_effectively_hidden(rslot) {
        if self.arena.event_handlers[rslot].get(key_down_byte) is Some(hid) {
          (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
          dispatched = true
          dispatched_slot = rslot
        }
      }
    }
  }
  // Global Ctrl/Meta shortcut chords (e.g. Ctrl+K / Cmd+K) reach root's global
  // shortcut handler even when a child control or dialog is focused, unless a
  // focused editable text input owns the standard editing chord.
  let rslot = self.arena.root_slot
  if has_ctrl_or_meta &&
    dispatched_slot != rslot &&
    rslot >= 0 &&
    rslot < self.arena.alive.length() &&
    self.arena.alive[rslot] &&
    !self.arena.is_slot_effectively_hidden(rslot) {
    let is_focused_text_edit_chord = if fslot >= 0 &&
      fslot < self.arena.alive.length() &&
      self.arena.alive[fslot] &&
      !self.arena.is_slot_effectively_hidden(fslot) {
      let role = self.arena.resolve_slot_a11y_role(
        fslot,
        fslot == self.arena.root_slot,
      )
      if role == @ui_protocol.A11yRole::TextInput ||
        role == @ui_protocol.A11yRole::MultilineTextInput {
        let vk = if key_code >= 97U && key_code <= 122U {
          key_code - 32U
        } else {
          key_code
        }
        vk == @ui_protocol.KEY_A ||
        vk == @ui_protocol.KEY_C ||
        vk == @ui_protocol.KEY_V ||
        vk == @ui_protocol.KEY_X ||
        vk == @ui_protocol.KEY_Y ||
        vk == @ui_protocol.KEY_Z ||
        vk == @ui_protocol.KEY_LEFT ||
        vk == @ui_protocol.KEY_RIGHT ||
        vk == @ui_protocol.KEY_HOME ||
        vk == @ui_protocol.KEY_END ||
        vk == @ui_protocol.KEY_BACKSPACE ||
        vk == @ui_protocol.KEY_DELETE
      } else {
        false
      }
    } else {
      false
    }
    if !is_focused_text_edit_chord {
      if self.arena.event_handlers[rslot].get(key_down_byte) is Some(hid) {
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
        dispatched = true
      }
    }
  }
  dispatched
}

///|
/// Find the best `Scroll` container slot at `(x, y)` that can consume `(dx, dy)` (chaining
/// up to ancestor `Scroll` containers when an inner scroll area is already at its boundary).
fn HeadlessApp::resolve_scroll_target_slot(
  self : HeadlessApp,
  x : Float,
  y : Float,
  dx : Float,
  dy : Float,
) -> Int32? {
  match self.arena.hit_test_scroll_slot(x, y) {
    None => None
    Some(deepest) => {
      let mut cur = deepest
      while cur != -1 && self.arena.alive[cur] {
        if self.arena.node_kind[cur] == @ui_protocol.NodeKind::Scroll {
          let (max_x, max_y) = self.arena.max_scroll_bounds_slot(cur)
          let (base_x, base_y) = match
            self.arena.smooth_scroll_targets.get(cur) {
            Some(pair) => pair
            None => (self.arena.scroll_x[cur], self.arena.scroll_y[cur])
          }
          let can_y = (dy > (0.0 : Float) && base_y < max_y - 0.5) ||
            (dy < (0.0 : Float) && base_y > 0.5)
          let can_x = (dx > (0.0 : Float) && base_x < max_x - 0.5) ||
            (dx < (0.0 : Float) && base_x > 0.5)
          if can_y || can_x {
            return Some(cur)
          }
        }
        cur = self.arena.parent[cur]
      }
      Some(deepest)
    }
  }
}

///|
/// Dispatch a `KeyUp` event to the currently focused node's handler.
pub fn HeadlessApp::release_key(
  self : HeadlessApp,
  key_code : UInt32,
  modifiers~ : Byte = b'\x00',
) -> Bool {
  let slot = self.arena.focused_slot
  if slot < 0 || !self.arena.alive[slot] {
    return false
  }
  match
    self.arena.event_handlers[slot].get(@ui_protocol.EventKind::KeyUp.to_byte()) {
    Some(hid) => {
      let evt = @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyUp,
        key_code~,
        modifiers~,
        repeat=false,
      )
      (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      true
    }
    None => false
  }
}

///|
/// Scroll the deepest scrollable `Scroll` container at `(x, y)` by `(dx, dy)` immediately
/// (clamped to laid-out content bounds with nested scroll chaining) and emit a `Scroll` event if bound,
/// or fall back to dispatching `EventKind::Scroll` to any hit node with a `Scroll` handler.
pub fn HeadlessApp::scroll(
  self : HeadlessApp,
  x : Float,
  y : Float,
  dx : Float,
  dy : Float,
) -> Bool {
  match self.resolve_scroll_target_slot(x, y, dx, dy) {
    Some(slot) => {
      self.arena.smooth_scroll_targets.remove(slot)
      self.arena.user_scrolled_slots[slot] = true
      let (max_x, max_y) = self.arena.max_scroll_bounds_slot(slot)
      let raw_x = self.arena.scroll_x[slot] + dx.to_double()
      let raw_y = self.arena.scroll_y[slot] + dy.to_double()
      let next_x = if raw_x < 0.0 {
        0.0
      } else if raw_x > max_x {
        max_x
      } else {
        raw_x
      }
      let next_y = if raw_y < 0.0 {
        0.0
      } else if raw_y > max_y {
        max_y
      } else {
        raw_y
      }
      self.arena.scroll_x[slot] = next_x
      self.arena.scroll_y[slot] = next_y
      if max_x > 0.5 || max_y > 0.5 {
        self.arena.scrollbar_alpha[slot] = (1.0 : Float)
      }
      let extra = if self.arena.has_deferred_offscreen_child(slot) {
        DIRTY_LAYOUT
      } else {
        DIRTY_NONE
      }
      self.arena.mark_dirty(
        slot,
        DIRTY_SCROLL | DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | extra,
      )
      if self.arena.event_handlers[slot].get(
          @ui_protocol.EventKind::Scroll.to_byte(),
        )
        is Some(hid) {
        let evt = @ui_protocol.EventFrame::Scroll(
          dx~,
          dy~,
          scroll_x=Float::from_double(next_x),
          scroll_y=Float::from_double(next_y),
        )
        (self.event_dispatcher)(@ui_protocol.HandlerId::new(hid), evt)
      }
      true
    }
    None =>
      match self.arena.hit_test(x, y, @ui_protocol.EventKind::Scroll) {
        Some(hit) => {
          let evt = @ui_protocol.EventFrame::Scroll(
            dx~,
            dy~,
            scroll_x=0.0,
            scroll_y=0.0,
          )
          (self.event_dispatcher)(hit.handler_id, evt)
          true
        }
        None => false
      }
  }
}

///|
/// Accumulate a smooth 120Hz wheel/trackpad scroll delta `(dx, dy)` at `(x, y)` with
/// clamped bounds, nested scroll chaining, and auto-fading overlay scrollbar feedback.
pub fn HeadlessApp::smooth_scroll(
  self : HeadlessApp,
  x : Float,
  y : Float,
  dx : Float,
  dy : Float,
) -> Bool {
  match self.resolve_scroll_target_slot(x, y, dx, dy) {
    Some(slot) =>
      self.arena.enqueue_smooth_scroll(slot, dx.to_double(), dy.to_double())
    None => false
  }
}

///|
/// Build the current flat backend-agnostic `DisplayList` (suitable for GPU 2D or CPU backends).
pub fn HeadlessApp::build_display_list(self : HeadlessApp) -> Array[DisplayOp] {
  let insp : InspectorConfig? = if self.inspector.enabled {
    Some(self.inspector)
  } else {
    None
  }
  self.arena.build_display_list(
    Float::from_int(self.width),
    Float::from_int(self.height),
    overlay=self.error_overlay,
    inspector=insp,
    stats=self.last_stats,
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
    effect_quality=self.effect_quality,
  )
}

///|
/// Rasterize the current frame and encode it as deterministic RGBA PNG bytes.
/// Optionally applies rounded window corners (`frame_radius`) and a focus-aware border
/// (`frame_border_color`, `frame_border_width`) when requested.
pub fn HeadlessApp::render_png_bytes(
  self : HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  frame_radius~ : Float = 0.0,
  frame_border_color? : @ui_protocol.Color,
  frame_border_width~ : Float = 1.0,
) -> Bytes {
  let fb = self.render_framebuffer(bg~)
  if frame_radius <= (0.0 : Float) && frame_border_color is None {
    return encode_png(fb)
  }
  let scale = Float::from_double(self.scale_factor)
  let scaled_radius = if frame_radius > (0.0 : Float) {
    frame_radius * scale
  } else {
    (0.0 : Float)
  }
  let (bcolor, bwidth) = match frame_border_color {
    Some(c) =>
      (
        c,
        if frame_border_width > (0.0 : Float) {
          frame_border_width * scale
        } else {
          (0.0 : Float)
        },
      )
    None => (@ui_protocol.Color::rgba(0, 0, 0, 0), (0.0 : Float))
  }
  let framed = apply_window_frame_rgba(
    Bytes::from_array(fb.raw_pixels()),
    fb.width(),
    fb.height(),
    radius=scaled_radius,
    border_color=bcolor,
    border_width=bwidth,
  )
  encode_png_rgba(fb.width(), fb.height(), framed)
}

///|
/// Offscreen software rasterization that safely falls back to the last valid non-zero logical
/// viewport dimensions (or `800x600`) when the window is minimized (`0x0`), ensuring automation
/// `capture` calls never stall or return empty images on hidden/minimized windows.
pub fn HeadlessApp::capture_offscreen_framebuffer(
  self : HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Framebuffer {
  let w = if self.width > 0 { self.width } else { 800 }
  let h = if self.height > 0 { self.height } else { 600 }
  if self.minimized && self.arena.root_slot != -1 {
    self.arena.compute_layout(Float::from_int(w), Float::from_int(h))
  }
  let insp : InspectorConfig? = if self.inspector.enabled {
    Some(self.inspector)
  } else {
    None
  }
  let ops = self.arena.build_display_list(
    Float::from_int(w),
    Float::from_int(h),
    overlay=self.error_overlay,
    inspector=insp,
    stats=self.last_stats,
  )
  rasterize_display_list(
    w,
    h,
    ops,
    bg~,
    scale_factor=self.scale_factor,
    effect_quality=self.effect_quality,
  )
}

///|
/// Offscreen PNG capture with automatic minimized-window fallback.
pub fn HeadlessApp::capture_offscreen_png_bytes(
  self : HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Bytes {
  encode_png(self.capture_offscreen_framebuffer(bg~))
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

///|
/// Read the active visual effect quality tier (`Auto`, `Full`, `Reduced`, `Minimal`).
pub fn HeadlessApp::effect_quality(
  self : HeadlessApp,
) -> @ui_protocol.EffectQuality {
  self.effect_quality
}

///|
/// Override the visual effect quality tier (useful for battery-saver degradation or deterministic tests).
pub fn HeadlessApp::set_effect_quality(
  self : HeadlessApp,
  quality : @ui_protocol.EffectQuality,
) -> Unit {
  self.effect_quality = quality
  set_global_effect_quality(quality)
}

///|
/// Resolve effective integer quality tier (`0=Full`, `1=Reduced`, `2=Minimal`).
pub fn HeadlessApp::resolved_effect_quality_tier(self : HeadlessApp) -> Int32 {
  match self.effect_quality {
    Auto | Full => 0
    Reduced => 1
    Minimal => 2
  }
}

///|
/// Collect frameless window drag & caption control regions ordered top-to-bottom.
pub fn HeadlessApp::window_hit_regions(
  self : HeadlessApp,
) -> Array[WindowHitRegion] {
  self.arena.collect_window_hit_regions()
}

///|
/// Query the effective frameless window hit region and caption control at logical `(x, y)`.
pub fn HeadlessApp::window_hit_at(
  self : HeadlessApp,
  x : Float,
  y : Float,
) -> (@ui_protocol.WindowRegion, @ui_protocol.WindowControl) {
  self.arena.window_hit_at(x, y)
}
