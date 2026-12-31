///|
/// Lifecycle state of a Naive UI-style top loading bar (`n-loading-bar` / `n-loading-progress`).
#derive(Eq, Debug)
pub(all) enum LoadingBarStatus {
  Idle
  Loading
  Finishing
  Error
}

///|
/// Reactive controller driving global or container-scoped 120Hz top loading bars
/// without timer-based `Signal` mutation (all progress ramps and opacity fades run on
/// `engine_core` render-thread animation tracks).
pub struct LoadingBarController {
  status : @ui_reactive.Signal[LoadingBarStatus]
  progress : @ui_reactive.Signal[Float]
  visible : @ui_reactive.Signal[Bool]
  generation : @ui_reactive.Signal[Int32]
}

///|
fn loading_bar_clamp_f32(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// Create a new idle `LoadingBarController` (`progress = 0.0`, `visible = false`).
pub fn LoadingBarController::new() -> LoadingBarController {
  {
    status: @ui_reactive.use_signal(LoadingBarStatus::Idle),
    progress: @ui_reactive.use_signal((0.0 : Float)),
    visible: @ui_reactive.use_signal(false),
    generation: @ui_reactive.use_signal(0),
  }
}

///|
/// Start (or cleanly restart) the loading bar: becomes visible and glides smoothly at 120Hz
/// from `0% -> 80%` with a slow ease-out curve.
pub fn LoadingBarController::start(self : LoadingBarController) -> Unit {
  @ui_reactive.batch(fn() {
    self.generation.set(self.generation.peek() + 1)
    self.status.set(LoadingBarStatus::Loading)
    self.progress.set((0.8 : Float))
    self.visible.set(true)
  })
}

///|
/// Complete the loading bar: swiftly accelerates to `100%` (250ms ease-out) and fades out
/// smoothly after reaching full width.
pub fn LoadingBarController::finish(self : LoadingBarController) -> Unit {
  @ui_reactive.batch(fn() {
    self.status.set(LoadingBarStatus::Finishing)
    self.progress.set((1.0 : Float))
    self.visible.set(false)
  })
}

///|
/// Indicate an error:
/// - While `Loading`: turns the bar to the error accent color (default `theme.danger`),
///   sweeps smoothly to `100%`, and fades out after a short hold.
/// - While `Idle` / inactive (before `start()`): triggers a full-width Naive UI red
///   breathing pulse (`0 -> 1.0 -> 0` opacity at `100%` width) without requiring `start()`.
pub fn LoadingBarController::error(self : LoadingBarController) -> Unit {
  @ui_reactive.batch(fn() {
    self.generation.set(self.generation.peek() + 1)
    self.status.set(LoadingBarStatus::Error)
    self.progress.set((1.0 : Float))
    self.visible.set(false)
  })
}

///|
/// Manually override loading progress (`percent` in `0.0..100.0`) with a smooth 120Hz glide
/// from the current visual position. Automatically enters `Loading` if currently idle.
pub fn LoadingBarController::update(
  self : LoadingBarController,
  percent : Float,
) -> Unit {
  let frac = loading_bar_clamp_f32(
    percent / (100.0 : Float),
    (0.0 : Float),
    (1.0 : Float),
  )
  @ui_reactive.batch(fn() {
    if self.status.peek() != LoadingBarStatus::Loading {
      self.status.set(LoadingBarStatus::Loading)
    }
    self.visible.set(true)
    self.progress.set(frac)
  })
}

///|
/// Immediately reset the loading bar back to `Idle` (`progress = 0.0`, hidden).
pub fn LoadingBarController::reset(self : LoadingBarController) -> Unit {
  @ui_reactive.batch(fn() {
    self.status.set(LoadingBarStatus::Idle)
    self.progress.set((0.0 : Float))
    self.visible.set(false)
  })
}

///|
/// Read the current `LoadingBarStatus` reactively (registers a dependency in effects/memos).
pub fn LoadingBarController::status(
  self : LoadingBarController,
) -> LoadingBarStatus {
  self.status.get()
}

///|
/// Read the current `LoadingBarStatus` without registering a reactive dependency.
pub fn LoadingBarController::status_peek(
  self : LoadingBarController,
) -> LoadingBarStatus {
  self.status.peek()
}

///|
/// Read the current normalized target progress (`0.0..1.0`) reactively.
pub fn LoadingBarController::progress(self : LoadingBarController) -> Float {
  self.progress.get()
}

///|
/// Read the current normalized target progress (`0.0..1.0`) without registering a dependency.
pub fn LoadingBarController::progress_peek(
  self : LoadingBarController,
) -> Float {
  self.progress.peek()
}

///|
/// Read whether the loading bar is currently active/visible reactively.
pub fn LoadingBarController::is_visible(self : LoadingBarController) -> Bool {
  self.visible.get()
}

///|
/// Read whether the loading bar is currently active/visible without registering a dependency.
pub fn LoadingBarController::is_visible_peek(
  self : LoadingBarController,
) -> Bool {
  self.visible.peek()
}

///|
let loading_bar_ctx : @ui_reactive.Context[LoadingBarController?] = @ui_reactive.create_context(
  None,
)

///|
/// Provide `controller` to all descendants built inside `render` so nested pages, cards,
/// and router hooks can obtain it via `use_loading_bar()`.
pub fn[T] provide_loading_bar(
  controller : LoadingBarController,
  render : () -> T,
) -> T {
  @ui_reactive.provide(loading_bar_ctx, Some(controller), render)
}

///|
/// Read the nearest provided `LoadingBarController` from context, if any.
pub fn use_loading_bar() -> LoadingBarController? {
  @ui_reactive.use_context(loading_bar_ctx)
}

///|
fn loading_bar_glow(color : @ui_protocol.Color) -> @ui_protocol.BoxShadow {
  @ui_protocol.BoxShadow::new(
    offset_x=0.0,
    offset_y=1.0,
    blur=6.0,
    spread=0.0,
    color={ ..color, a: b'\x99', },
  )
}

///|
fn loading_bar_tx_for(frac : Float, track_w : Float) -> Float {
  let clamped = loading_bar_clamp_f32(frac, (0.0 : Float), (1.0 : Float))
  -((1.0 : Float) - clamped) * track_w
}

///|
/// Global or container-scoped Naive UI-inspired top loading bar (`n-loading-bar`).
///
/// - Global viewport mode (`fixed=true`): uses `PositionMode::Fixed` pinned to the top edge
///   at `top_offset` with high `z_index` (default `950`), `clip_overflow=true`, and
///   `pointer_events_none=true`.
/// - Local container mode (`fixed=false`): uses `PositionMode::Absolute` pinned to the top
///   edge of its parent card/panel with `z_index` defaulting to `0` and WITHOUT pushing a
///   square inner `clip_overflow`, so an enclosing rounded container (`loading_bar_container`)
///   cleanly clips both ends of the bar along its rounded corners.
///
/// Progress and fade-out animations are driven purely by 120Hz `engine_core` transform and
/// opacity tracks (zero per-frame layout invalidation and 0% idle CPU).
pub fn loading_bar_host(
  controller : LoadingBarController,
  fixed~ : Bool = true,
  height~ : Float = 2.5,
  top_offset~ : Float = 0.0,
  color_loading? : @ui_protocol.Color,
  color_error? : @ui_protocol.Color,
  z_index? : Int32,
  test_id? : String,
) -> @ui_dsl.Node {
  let bar_h = if height < (1.0 : Float) { (1.0 : Float) } else { height }
  let rad = if fixed { bar_h * (0.5 : Float) } else { (0.0 : Float) }
  let eff_z_index = match z_index {
    Some(z) => z
    None => if fixed { 950 } else { 0 }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let init_color = match color_loading {
    Some(c) => c
    None => t0.accent_primary
  }
  let fill = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(bar_h),
    bg=init_color,
    radius=rad,
    shadow=loading_bar_glow(init_color),
    style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
    children=[],
  )
  let pos_mode = if fixed {
    @ui_protocol.PositionMode::Fixed
  } else {
    @ui_protocol.PositionMode::Absolute
  }
  // Reserve 8px transparent glow headroom below the bar. Only clip on `host` in global
  // fixed mode; in local mode (`fixed=false`) inherit the enclosing card's rounded clip
  // so top-left and top-right corners stay cleanly clipped along the card radius.
  let host_props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.position(pos_mode),
    @ui_dsl.top(top_offset),
    @ui_dsl.left(0.0),
    @ui_dsl.right(0.0),
    @ui_dsl.h(bar_h + (8.0 : Float)),
    @ui_dsl.z_index(eff_z_index),
    @ui_dsl.align(@ui_protocol.Align::Start),
    @ui_dsl.pointer_events_none(),
    @ui_dsl.opacity(0.0),
  ]
  if fixed {
    host_props.push(@ui_dsl.clip_overflow())
  }
  let host = @ui_dsl.row(style=@ui_dsl.Style::of(host_props), test_id?, children=[
    fill,
  ])
  let host_rect = @ui_dsl.use_node_rect(host)
  let last_gen : Ref[Int32] = Ref(-1)
  let last_status : Ref[LoadingBarStatus] = Ref(LoadingBarStatus::Idle)
  let initialized : Ref[Bool] = Ref(false)

  // Short one-shot breath hold timer used exclusively when `error()` is triggered from
  // an inactive state (`Idle` / `Finishing` / repeated `Error`): fades in 0 -> 1.0 over
  // 180ms, holds briefly, then releases the frame timer and fades 1.0 -> 0.0 on the
  // render thread so idle CPU stays 0% and `settle()` completes cleanly.
  let breath_active : Ref[Bool] = Ref(false)
  let breath_remaining_ms : Ref[Double] = Ref(0.0)
  let disarm_breath = fn() {
    if breath_active.val {
      breath_active.val = false
      breath_remaining_ms.val = 0.0
      @ui_protocol.end_frame_timer()
    }
  }
  let arm_breath = fn(hold_ms : Double) {
    breath_remaining_ms.val = hold_ms
    if !breath_active.val {
      breath_active.val = true
      @ui_protocol.begin_frame_timer()
    }
  }
  @ui_reactive.on_cleanup(disarm_breath)
  @ui_dsl.on_frame_step(fn(dt_ms) {
    if !breath_active.val || dt_ms <= 0.0 {
      return
    }
    breath_remaining_ms.val = breath_remaining_ms.val - dt_ms
    if breath_remaining_ms.val <= 0.0 {
      disarm_breath()
      @ui_protocol.emit_set_transition(
        host.id(),
        0xFFFFU,
        @ui_protocol.Transition::Tween(
          duration_ms=360.0,
          easing=@ui_protocol.Easing::EaseInOut,
        ),
      )
      @ui_protocol.emit_set_visual(host.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        opacity: Some((0.0 : Float)),
        transition_delay_ms: Some((0.0 : Float)),
      })
    }
  })

  let resolve_width = fn(rect_w : Float) -> Float {
    if rect_w > (1.0 : Float) {
      rect_w
    } else if fixed {
      let vw = @ui_protocol.viewport_size().0
      if vw > (1.0 : Float) {
        vw
      } else {
        (1280.0 : Float)
      }
    } else {
      (400.0 : Float)
    }
  }

  let _ = @ui_reactive.use_effect(fn() {
    let st = controller.status.get()
    let prog = controller.progress.get()
    let gen = controller.generation.get()
    let theme = @ui_dsl.use_theme()
    let rect = host_rect.get()
    let track_w = resolve_width(rect.width)
    let active_color = match st {
      Error =>
        match color_error {
          Some(c) => c
          None => theme.danger
        }
      _ =>
        match color_loading {
          Some(c) => c
          None => theme.accent_primary
        }
    }
    let active_glow = loading_bar_glow(active_color)

    // Semantics update (`A11yRole::ProgressBar`)
    let pct = (loading_bar_clamp_f32(prog, (0.0 : Float), (1.0 : Float)) *
    (100.0 : Float) +
    (0.5 : Float)).to_int()
    let state_bits = match st {
      Idle => @ui_protocol.A11Y_STATE_HIDDEN
      Loading => @ui_protocol.A11Y_STATE_LIVE_POLITE
      Finishing => @ui_protocol.A11Y_STATE_LIVE_POLITE
      Error =>
        @ui_protocol.A11Y_STATE_INVALID | @ui_protocol.A11Y_STATE_LIVE_ASSERTIVE
    }
    let label = match st {
      Error => "Loading failed"
      _ => "Loading progress"
    }
    @ui_protocol.emit_set_semantics(host.id(), {
      role: Some(@ui_protocol.A11yRole::ProgressBar),
      label: Some(label),
      value: Some("\{pct}%"),
      description: None,
      state_bits: Some(state_bits),
    })

    let prev_gen = last_gen.val
    let prev_status = last_status.val
    let is_first = !initialized.val
    initialized.val = true
    last_gen.val = gen
    last_status.val = st

    if is_first && st == LoadingBarStatus::Idle {
      @ui_protocol.emit_set_transition(
        host.id(),
        0U,
        @ui_protocol.Transition::Instant,
      )
      @ui_protocol.emit_set_visual(host.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        opacity: Some((0.0 : Float)),
        transition_delay_ms: Some((0.0 : Float)),
      })
      @ui_protocol.emit_set_transition(
        fill.id(),
        0U,
        @ui_protocol.Transition::Instant,
      )
      @ui_protocol.emit_set_visual(fill.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(active_color),
        shadow: Some(active_glow),
        transition_delay_ms: Some((0.0 : Float)),
      })
      @ui_protocol.emit_set_transform(
        fill.id(),
        @ui_protocol.Transform2D::translate(-track_w, 0.0),
      )
      return
    }

    match st {
      Idle => {
        disarm_breath()
        @ui_protocol.emit_set_transition(
          host.id(),
          0U,
          @ui_protocol.Transition::Instant,
        )
        @ui_protocol.emit_set_visual(host.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
          transition_delay_ms: Some((0.0 : Float)),
        })
        @ui_protocol.emit_set_transition(
          fill.id(),
          0U,
          @ui_protocol.Transition::Instant,
        )
        @ui_protocol.emit_set_visual(fill.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(active_color),
          shadow: Some(active_glow),
          transition_delay_ms: Some((0.0 : Float)),
        })
        @ui_protocol.emit_set_transform(
          fill.id(),
          @ui_protocol.Transform2D::translate(-track_w, 0.0),
        )
      }
      Loading => {
        disarm_breath()
        let is_fresh_start = gen != prev_gen
        let entered_from_inactive = prev_status != LoadingBarStatus::Loading
        if is_fresh_start || entered_from_inactive {
          // 1) Snap host visible immediately and reset fill to 0% before starting ramp.
          @ui_protocol.emit_set_transition(
            host.id(),
            0U,
            @ui_protocol.Transition::Instant,
          )
          @ui_protocol.emit_set_visual(host.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            opacity: Some((1.0 : Float)),
            transition_delay_ms: Some((0.0 : Float)),
          })
          @ui_protocol.emit_set_transition(
            fill.id(),
            0U,
            @ui_protocol.Transition::Instant,
          )
          @ui_protocol.emit_set_visual(fill.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(active_color),
            shadow: Some(active_glow),
            transition_delay_ms: Some((0.0 : Float)),
          })
          @ui_protocol.emit_set_transform(
            fill.id(),
            @ui_protocol.Transform2D::translate(-track_w, 0.0),
          )
          // 2) Drive 120Hz smooth ease-out ramp (2400ms for start(), 220ms for direct update()).
          let ramp_ms : Float = if is_fresh_start { 2400.0 } else { 220.0 }
          @ui_protocol.emit_set_transition(
            fill.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=ramp_ms,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          @ui_protocol.emit_set_transform(
            fill.id(),
            @ui_protocol.Transform2D::translate(
              loading_bar_tx_for(prog, track_w),
              0.0,
            ),
          )
        } else {
          // Smooth manual update() or container resize/theme change while Loading.
          @ui_protocol.emit_set_transition(
            fill.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=220.0,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          @ui_protocol.emit_set_visual(fill.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(active_color),
            shadow: Some(active_glow),
            transition_delay_ms: Some((0.0 : Float)),
          })
          @ui_protocol.emit_set_transform(
            fill.id(),
            @ui_protocol.Transform2D::translate(
              loading_bar_tx_for(prog, track_w),
              0.0,
            ),
          )
        }
      }
      Finishing => {
        disarm_breath()
        if prev_status == LoadingBarStatus::Loading {
          // Fast 250ms ease-out completion to 100%.
          @ui_protocol.emit_set_transition(
            fill.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=250.0,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          @ui_protocol.emit_set_visual(fill.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(active_color),
            shadow: Some(active_glow),
            transition_delay_ms: Some((0.0 : Float)),
          })
          @ui_protocol.emit_set_transform(
            fill.id(),
            @ui_protocol.Transform2D::identity(),
          )
          // Fade host opacity out AFTER the bar visibly reaches 100%.
          @ui_protocol.emit_set_transition(
            host.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=220.0,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          @ui_protocol.emit_set_visual(host.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            opacity: Some((0.0 : Float)),
            transition_delay_ms: Some((220.0 : Float)),
          })
        } else if prev_status == LoadingBarStatus::Idle || is_first {
          // Clean no-op when finish() is invoked while idle (never leaves stuck bar).
          @ui_protocol.emit_set_transition(
            host.id(),
            0U,
            @ui_protocol.Transition::Instant,
          )
          @ui_protocol.emit_set_visual(host.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            opacity: Some((0.0 : Float)),
            transition_delay_ms: Some((0.0 : Float)),
          })
          @ui_protocol.emit_set_transition(
            fill.id(),
            0U,
            @ui_protocol.Transition::Instant,
          )
          @ui_protocol.emit_set_transform(
            fill.id(),
            @ui_protocol.Transform2D::translate(-track_w, 0.0),
          )
        } else {
          // Theme change while finishing: update color only.
          @ui_protocol.emit_set_visual(fill.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(active_color),
            shadow: Some(active_glow),
          })
        }
      }
      Error => {
        let is_new_error = prev_status != LoadingBarStatus::Error ||
          gen != prev_gen
        if is_new_error {
          if prev_status == LoadingBarStatus::Loading {
            disarm_breath()
            // Already loading: turn bar red and sweep swiftly to 100%.
            @ui_protocol.emit_set_transition(
              fill.id(),
              0xFFFFU,
              @ui_protocol.Transition::Tween(
                duration_ms=240.0,
                easing=@ui_protocol.Easing::EaseOut,
              ),
            )
            @ui_protocol.emit_set_visual(fill.id(), {
              ..@ui_protocol.VisualStyle::empty(),
              bg_color: Some(active_color),
              shadow: Some(active_glow),
              transition_delay_ms: Some((0.0 : Float)),
            })
            @ui_protocol.emit_set_transform(
              fill.id(),
              @ui_protocol.Transform2D::identity(),
            )
            // Hold red error bar briefly (360ms) before fading smoothly to 0.
            @ui_protocol.emit_set_transition(
              host.id(),
              0xFFFFU,
              @ui_protocol.Transition::Tween(
                duration_ms=260.0,
                easing=@ui_protocol.Easing::EaseOut,
              ),
            )
            @ui_protocol.emit_set_visual(host.id(), {
              ..@ui_protocol.VisualStyle::empty(),
              opacity: Some((0.0 : Float)),
              transition_delay_ms: Some((360.0 : Float)),
            })
          } else {
            // Direct error() from Idle / Finishing / repeated Error:
            // Full-width (tx=0.0) Naive UI red breathing pulse (0 -> 1.0 -> hold -> 0).
            @ui_protocol.emit_set_transition(
              fill.id(),
              0U,
              @ui_protocol.Transition::Instant,
            )
            @ui_protocol.emit_set_visual(fill.id(), {
              ..@ui_protocol.VisualStyle::empty(),
              bg_color: Some(active_color),
              shadow: Some(active_glow),
              transition_delay_ms: Some((0.0 : Float)),
            })
            @ui_protocol.emit_set_transform(
              fill.id(),
              @ui_protocol.Transform2D::identity(),
            )
            // Phase 1: breathe IN smoothly from opacity 0.0 -> 1.0 over 180ms.
            @ui_protocol.emit_set_transition(
              host.id(),
              0U,
              @ui_protocol.Transition::Instant,
            )
            @ui_protocol.emit_set_visual(host.id(), {
              ..@ui_protocol.VisualStyle::empty(),
              opacity: Some((0.0 : Float)),
              transition_delay_ms: Some((0.0 : Float)),
            })
            @ui_protocol.emit_set_transition(
              host.id(),
              0xFFFFU,
              @ui_protocol.Transition::Tween(
                duration_ms=180.0,
                easing=@ui_protocol.Easing::EaseOut,
              ),
            )
            @ui_protocol.emit_set_visual(host.id(), {
              ..@ui_protocol.VisualStyle::empty(),
              opacity: Some((1.0 : Float)),
              transition_delay_ms: Some((0.0 : Float)),
            })
            // Phase 2 scheduled after 340ms (180ms fade-in + 160ms peak hold).
            arm_breath(340.0)
          }
        } else {
          // Theme change while in Error state: update color only.
          @ui_protocol.emit_set_visual(fill.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(active_color),
            shadow: Some(active_glow),
          })
        }
      }
    }
  })

  host
}

///|
/// Clipped container wrapper with a scoped local `loading_bar_host(controller, fixed=false)`
/// pinned cleanly to its top edge (analogous to Naive UI `<n-loading-bar-provider :to="...">`).
/// Always preserves `clip_overflow()` on the outer container so rounded card corners cleanly
/// clip both ends of the progress bar.
pub fn loading_bar_container(
  controller : LoadingBarController,
  height~ : Float = 2.5,
  style? : @ui_dsl.Style,
  test_id? : String,
  children : Array[@ui_dsl.Node],
) -> @ui_dsl.Node {
  let final_style = match style {
    Some(extra) => extra.merge([@ui_dsl.clip_overflow()])
    None => @ui_dsl.Style::of([@ui_dsl.clip_overflow()])
  }
  let all_children = children.copy()
  // Place scoped local host last with z_index=0 and no square inner clip so it renders
  // above children while honoring the outer container's rounded clip & ancestor scroll clip.
  all_children.push(
    loading_bar_host(
      controller,
      fixed=false,
      height~,
      top_offset=0.0,
      z_index=0,
    ),
  )
  @ui_dsl.column(style=final_style, test_id?, children=all_children)
}
