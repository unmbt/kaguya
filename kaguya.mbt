///|
/// Mount a declarative UI root onto a `HeadlessApp` using direct in-process command routing.
/// Enables `ui_reactive` guardrail diagnostics by default so untracked signal reads in tests surface immediately.
pub fn mount_headless_direct(
  app : @engine_core.HeadlessApp,
  root : () -> @ui_dsl.Node,
  diagnostics~ : Bool = true,
) -> (@ui_dsl.Node, @ui_reactive.ReactiveScope) {
  @ui_reactive.set_diagnostics_enabled(diagnostics)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  let mounted = @ui_reactive.with_scope(root)
  app.advance()
  mounted
}

///|
/// Mount a declarative UI root onto a `HeadlessApp` using binary batch command transport.
/// Enables `ui_reactive` guardrail diagnostics by default so untracked signal reads in tests surface immediately.
pub fn mount_headless_batched(
  app : @engine_core.HeadlessApp,
  root : () -> @ui_dsl.Node,
  diagnostics~ : Bool = true,
) -> (@ui_dsl.Node, @ui_reactive.ReactiveScope) {
  @ui_reactive.set_diagnostics_enabled(diagnostics)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_direct_sink()
  @ui_protocol.set_batch_sink(fn(bytes) {
    try {
      let _ = app.apply_binary_batch(bytes)
      0
    } catch {
      _ => -1
    }
  })
  let mounted = @ui_reactive.with_scope(root)
  let _ = @ui_protocol.flush_frame()
  app.advance()
  mounted
}

///|
/// Re-export common declarative primitives for concise application code.
pub using @ui_dsl {
  type Node,
  type ThemeMode,
  type ThemePreference,
  type ThemeTokens,
  animate_enter,
  bind_layout_style,
  bind_text_style,
  bind_transform,
  bind_visual_style,
  column,
  component,
  escape_instance_key,
  for_each,
  for_each_reactive,
  grid,
  group,
  hot_swap_component,
  image_rgba,
  overlay,
  provide_theme,
  reset_dsl_mounts,
  row,
  show,
  text,
  text_dyn,
  theme_transition,
  use_theme,
  use_theme_peek,
  use_theme_signal,
  with_semantics,
}

///|
/// Re-export common reactive hooks.
pub using @ui_reactive {
  type Context,
  type ContextSnapshot,
  type Effect,
  type Memo,
  type ReactiveDiagnostic,
  type ReactiveEdgeSnapshot,
  type ReactiveGraphSnapshot,
  type ReactiveNodeKind,
  type ReactiveNodeSnapshot,
  type ReactiveScope,
  type Selector,
  type Signal,
  type StateLookup,
  type StateStoreHook,
  batch,
  capture_context_snapshot,
  clear_reactive_graph,
  create_context,
  format_diagnostic,
  on_cleanup,
  provide,
  set_diagnostics_enabled,
  set_graph_tracking_enabled,
  snapshot_reactive_graph,
  take_diagnostics,
  untracked,
  use_context,
  use_effect,
  use_ephemeral,
  use_memo,
  use_selector,
  use_signal,
  use_signal_json,
  use_signal_keyed,
  use_signal_retained,
  with_context_snapshot,
  with_instance_path,
}

///|
/// Re-export common protocol style types.
pub using @ui_protocol {
  type A11yAction,
  type A11yProps,
  type A11yRole,
  type Align,
  type BoxShadow,
  type Color,
  type Direction,
  type DisplayMode,
  type Edge,
  type FlexWrap,
  type FontWeight,
  type GridTrack,
  type Justify,
  type PositionMode,
  type Size,
  type Transition,
}

///|
/// Re-export standard widgets.
pub using @ui_widgets {
  type BadgeVariant,
  type ButtonVariant,
  type ModalAnimation,
  type TabItem,
  type TextEditSnapshot,
  type TextEditState,
  type TextKeyAction,
  type VirtualListState,
  accordion,
  badge,
  button,
  card,
  checkbox,
  divider,
  modal,
  progress_bar,
  radio_group,
  scroll_view,
  select,
  slider,
  switch_toggle,
  tabs,
  text_area,
  text_input,
  virtual_list,
  virtual_list_dynamic,
}

///|
/// Re-export headless test host, automation dispatcher, and offscreen rendering primitives.
pub using @engine_core {
  type A11yNode,
  type A11yTreeSnapshot,
  type A11yTreeUpdate,
  type AutomationAct,
  type AutomationActionResult,
  type AutomationDispatcher,
  type AutomationIdleResult,
  type AutomationInput,
  type AutomationRefEntry,
  type AutomationSession,
  type AutomationTarget,
  type BoxModelMetrics,
  type CompactSnapshotLine,
  type DamageRect,
  type DirtyHeatmapEntry,
  type ErrorOverlay,
  type FrameStats,
  type Framebuffer,
  type HeadlessApp,
  type HeadlessError,
  type ImeComposition,
  type InspectedNodeInfo,
  type InspectorConfig,
  type LaidOutText,
  type NodeArena,
  type PixelDiffResult,
  type Rect,
  type ScriptRunReport,
  type ShapedParagraph,
  type TextCacheStats,
  a11y_role_name,
  diff_a11y_trees,
  diff_framebuffer,
  encode_png,
  format_dirty_mask,
  stitch_horizontal_strip,
}
