///|
/// Phase 21 Two-Layer Headless Primitives (`packages/ui_base`):
/// Zero-style behavioral primitives composed by `packages/ui_widgets` so A11y,
/// keyboard roving navigation, focus rings, and floating hover/click/focus state
/// live in `ui_base` rather than being duplicated in styled widgets.

///|
/// Interaction mode that opens/closes a `headless_floating_popover`.
#derive(Eq, Debug)
pub(all) enum FloatingTriggerMode {
  Hover
  Click
  Focus
  Manual
}

///|
/// Zero-style headless floating popover primitive managing open state, trigger A11y
/// (`A11yRole::Button` + `A11Y_STATE_EXPANDED`), `Hover` (with hover-bridge leave grace
/// so users can interact with popup contents!), `Click`, `Focus`, and `Manual` modes,
/// `delay_ms` open delay, viewport-clamped `compute_floating_position` with memoized
/// floating dimensions (no redundant layout cycle!), reactive `resolved_placement`,
/// `Escape` dismissal, and optional click-outside backdrop.
pub fn headless_floating_popover(
  open? : @ui_reactive.Signal[Bool],
  trigger_mode~ : FloatingTriggerMode = FloatingTriggerMode::Click,
  placement~ : FloatingPlacement = FloatingPlacement::Top,
  offset~ : Float = 8.0,
  padding~ : Float = 8.0,
  flip~ : Bool = true,
  shift~ : Bool = true,
  overlap~ : Bool = false,
  overlap_signal? : @ui_reactive.Signal[Bool],
  keep_alive_on_hover~ : Bool = true,
  match_trigger_width~ : Bool = false,
  anchor_point? : @ui_reactive.Signal[(Float, Float)],
  delay_ms~ : Float = 0.0,
  leave_delay_ms~ : Float = 100.0,
  close_on_outside_click~ : Bool = true,
  fallback_width~ : Float = 220.0,
  fallback_height~ : Float = 96.0,
  trigger_label~ : String = "",
  backdrop_z_index~ : Int32 = 749,
  exit_transition? : @ui_protocol.Transition,
  exit_opacity~ : Float = 0.0,
  exit_sx~ : Float = 0.94,
  exit_sy~ : Float = 0.94,
  on_open_change? : (Bool) -> Unit,
  on_position_computed? : (FloatingPosition, @ui_dsl.NodeRect, Float, Float) -> Unit,
  test_id? : String,
  render_trigger~ : (@ui_reactive.Signal[Bool]) -> @ui_dsl.Node,
  render_content~ : (() -> Unit, @ui_reactive.Signal[FloatingPlacement]) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let open_sig = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let resolved_placement = @ui_reactive.use_signal(placement)
  let set_open = fn(next : Bool) {
    if open_sig.peek() != next {
      open_sig.set(next)
      if on_open_change is Some(cb) {
        cb(next)
      }
    }
  }
  let close = fn() { set_open(false) }

  let trigger_node = render_trigger(open_sig)
  let wrapper = @ui_dsl.row(test_id?, children=[trigger_node])

  // Emit trigger A11y state for Click/Focus popovers
  if trigger_mode == FloatingTriggerMode::Click ||
    trigger_mode == FloatingTriggerMode::Focus {
    let _ = @ui_reactive.use_effect(fn() {
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if open_sig.get() {
        bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
      }
      @ui_protocol.emit_set_semantics(wrapper.id(), {
        role: Some(@ui_protocol.A11yRole::Button),
        label: if trigger_label.length() > 0 {
          Some(trigger_label)
        } else {
          None
        },
        value: None,
        description: None,
        state_bits: Some(bits),
      })
    })
  }

  // Hover open delay + hover-bridge close grace timer (keeps popup interactive!)
  let trigger_hovered : Ref[Bool] = Ref(false)
  let content_hovered : Ref[Bool] = Ref(false)
  let pending_open : Ref[Bool] = Ref(false)
  let pending_close : Ref[Bool] = Ref(false)
  let timer_elapsed : Ref[Double] = Ref(0.0)
  let timer_running : Ref[Bool] = Ref(false)
  let stop_timer = fn() {
    pending_open.val = false
    pending_close.val = false
    timer_elapsed.val = 0.0
    if timer_running.val {
      timer_running.val = false
      @ui_protocol.end_frame_timer()
    }
  }
  let start_timer = fn() {
    timer_elapsed.val = 0.0
    if !timer_running.val {
      timer_running.val = true
      @ui_protocol.begin_frame_timer()
    }
  }
  if trigger_mode == FloatingTriggerMode::Hover {
    @ui_dsl.on_frame_step(fn(dt_ms) {
      if dt_ms <= 0.0 {
        return
      }
      if pending_open.val {
        timer_elapsed.val = timer_elapsed.val + dt_ms
        if timer_elapsed.val >= delay_ms.to_double() {
          stop_timer()
          set_open(true)
        }
      } else if pending_close.val {
        if trigger_hovered.val || content_hovered.val {
          stop_timer()
          return
        }
        timer_elapsed.val = timer_elapsed.val + dt_ms
        if timer_elapsed.val >= leave_delay_ms.to_double() {
          stop_timer()
          set_open(false)
        }
      }
    })
  }
  @ui_reactive.on_cleanup(fn() { stop_timer() })

  let schedule_hover_close = fn() {
    if trigger_hovered.val || content_hovered.val {
      return
    }
    if leave_delay_ms > (0.0 : Float) {
      pending_open.val = false
      pending_close.val = true
      start_timer()
    } else {
      stop_timer()
      set_open(false)
    }
  }

  match trigger_mode {
    Hover => {
      let hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => {
            trigger_hovered.val = true
            pending_close.val = false
            if delay_ms > (0.0 : Float) && !open_sig.peek() {
              pending_open.val = true
              start_timer()
            } else {
              stop_timer()
              set_open(true)
            }
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => {
            trigger_hovered.val = false
            schedule_hover_close()
          }
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => {
            stop_timer()
            set_open(false)
          }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::PointerEnter,
        hid,
      )
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::PointerLeave,
        hid,
      )
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    Click => {
      let hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => set_open(!open_sig.peek())
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE {
              set_open(!open_sig.peek())
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              set_open(false)
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    Focus => {
      let hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Focus(focused=is_foc) => set_open(is_foc)
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => set_open(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::FocusChange,
        hid,
      )
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      if trigger_node.id() != wrapper.id() {
        @ui_protocol.emit_bind_event(
          trigger_node.id(),
          @ui_protocol.EventKind::FocusChange,
          hid,
        )
        @ui_protocol.emit_bind_event(
          trigger_node.id(),
          @ui_protocol.EventKind::KeyDown,
          hid,
        )
      }
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    Manual => ()
  }

  let backdrop_layer = if close_on_outside_click &&
    trigger_mode != FloatingTriggerMode::Hover &&
    trigger_mode != FloatingTriggerMode::Manual {
    @ui_dsl.show(fn() { open_sig.get() }, fn() {
      let bd = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        right=0.0,
        top=0.0,
        bottom=0.0,
        z_index=backdrop_z_index,
        test_id?=test_id.map(fn(p) { "\{p}-backdrop" }),
        children=[],
      )
      let bd_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => close()
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => close()
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        bd.id(),
        @ui_protocol.EventKind::Click,
        bd_hid,
      )
      @ui_protocol.emit_bind_event(
        bd.id(),
        @ui_protocol.EventKind::KeyDown,
        bd_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
      bd
    })
  } else {
    @ui_dsl.group(children=[])
  }

  let popup_layer = @ui_dsl.show(
    fn() { open_sig.get() },
    exit_transition?,
    exit_opacity~,
    exit_sx~,
    exit_sy~,
    fn() {
      let anchor_rect_opt = match anchor_point {
        Some(_) => None
        None => Some(@ui_dsl.use_node_rect(wrapper))
      }
      let pop_node = render_content(close, resolved_placement)
      let pop_rect = @ui_dsl.use_node_rect(pop_node)
      // Memoize only (width, height) so changing (left, top) never triggers a redundant layout cycle!
      let pop_size = @ui_reactive.use_memo(fn() {
        let pr = pop_rect.get()
        (
          if pr.width > (1.0 : Float) {
            pr.width
          } else {
            fallback_width
          },
          if pr.height > (1.0 : Float) {
            pr.height
          } else {
            fallback_height
          },
        )
      })
      @ui_dsl.bind_layout_style(pop_node, fn() {
        let ar : @ui_dsl.NodeRect = match anchor_point {
          Some(pt_sig) => {
            let (px, py) = pt_sig.get()
            { x: px, y: py, width: (0.0 : Float), height: (0.0 : Float), }
          }
          None =>
            match anchor_rect_opt {
              Some(ar_sig) => ar_sig.get()
              None =>
                {
                  x: (0.0 : Float),
                  y: (0.0 : Float),
                  width: (0.0 : Float),
                  height: (0.0 : Float),
                }
            }
        }
        let eff_overlap = match overlap_signal {
          Some(os) => os.get()
          None => overlap
        }
        let (raw_fw, fh) = pop_size.get()
        let fw = if match_trigger_width && ar.width > (1.0 : Float) {
          ar.width
        } else {
          raw_fw
        }
        let (vp_w_raw, vp_h_raw) = @ui_protocol.viewport_size()
        let vp_w = if vp_w_raw > (0.0 : Float) {
          vp_w_raw
        } else {
          (1280.0 : Float)
        }
        let vp_h = if vp_h_raw > (0.0 : Float) {
          vp_h_raw
        } else {
          (720.0 : Float)
        }
        let pos = compute_floating_position(
          anchor=ar,
          floating_width=fw,
          floating_height=fh,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement~,
          offset~,
          padding~,
          flip~,
          shift~,
          overlap=eff_overlap,
        )
        if resolved_placement.peek() != pos.placement {
          resolved_placement.set(pos.placement)
        }
        if on_position_computed is Some(cb) {
          cb(pos, ar, fw, fh)
        }
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
          width: if match_trigger_width && ar.width > (1.0 : Float) {
            Some(@ui_protocol.Size::Px(ar.width))
          } else {
            None
          },
        }
      })
      if trigger_mode == FloatingTriggerMode::Hover && keep_alive_on_hover {
        let phid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => {
              content_hovered.val = true
              pending_close.val = false
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => {
              content_hovered.val = false
              schedule_hover_close()
            }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          pop_node.id(),
          @ui_protocol.EventKind::PointerEnter,
          phid,
        )
        @ui_protocol.emit_bind_event(
          pop_node.id(),
          @ui_protocol.EventKind::PointerLeave,
          phid,
        )
        @ui_reactive.on_cleanup(fn() {
          content_hovered.val = false
          @ui_protocol.unregister_handler(phid)
        })
      }
      pop_node
    },
  )

  @ui_dsl.group(children=[wrapper, backdrop_layer, popup_layer])
}

///|
/// Zero-style headless checkbox primitive wiring `A11yRole::CheckBox`, reactive
/// checked/indeterminate/disabled semantics, `Click` + `Space`/`Enter` toggling,
/// and `FocusChange` tracking.
pub fn headless_checkbox(
  checked : @ui_reactive.Signal[Bool],
  indeterminate~ : () -> Bool = fn() { false },
  label~ : String = "",
  disabled~ : Bool = false,
  on_change~ : (Bool) -> Unit = fn(_) {  },
  render~ : (@ui_reactive.Signal[Bool], @ui_reactive.Signal[Bool]) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let focused = @ui_reactive.use_signal(false)
  let node = render(checked, focused)
  let _ = @ui_reactive.use_effect(fn() {
    let on = checked.get()
    let indet = indeterminate()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if on && !indet {
      bits = bits | @ui_protocol.A11Y_STATE_CHECKED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::CheckBox),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: Some(
        if indet {
          "mixed"
        } else if on {
          "checked"
        } else {
          "unchecked"
        },
      ),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let toggle = fn() {
      let next = !checked.peek()
      checked.set(next)
      on_change(next)
    }
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          toggle()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_SPACE ||
            key_code == @ui_protocol.KEY_ENTER {
            toggle()
          }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::Click, hid)
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      hid,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  node
}

///|
/// Compute the next enabled index when stepping `delta` (+1 or -1) over `count`
/// items, skipping any index where `is_disabled(i)` is true.
pub fn roving_next_enabled(
  start : Int32,
  count : Int32,
  delta : Int32,
  is_disabled : (Int32) -> Bool,
) -> Int32 {
  if count <= 0 {
    return -1
  }
  let mut cur = (start + delta + count) % count
  for _ in 0..<count {
    if !is_disabled(cur) {
      return cur
    }
    cur = (cur + delta + count) % count
  }
  start
}

///|
/// Zero-style headless radio group primitive (`A11yRole::RadioGroup` + `A11yRole::RadioButton`)
/// with roving `Arrow`/`Home`/`End`/`Space`/`Enter` keyboard navigation that skips
/// `disabled_values`, plus per-item `FocusChange` tracking.
pub fn headless_radio_group(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  disabled~ : Bool = false,
  disabled_values~ : Array[String] = [],
  on_change~ : (String) -> Unit = fn(_) {  },
  render_item~ : (Int32, String, String, Bool, @ui_reactive.Signal[Bool]) -> @ui_dsl.Node,
  render_group~ : (Array[@ui_dsl.Node]) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let n = options.length()
  let is_opt_dis = fn(idx : Int32) -> Bool {
    if disabled || idx < 0 || idx >= n {
      true
    } else {
      disabled_values.contains(options[idx].0)
    }
  }
  let select_idx = fn(idx : Int32) {
    if idx >= 0 && idx < n && !is_opt_dis(idx) {
      let val = options[idx].0
      selected.set(val)
      on_change(val)
    }
  }
  let item_nodes : Array[@ui_dsl.Node] = Array(capacity=n)
  for idx in 0..<n {
    let (opt_val, opt_label) = options[idx]
    let opt_dis = is_opt_dis(idx)
    let opt_focused = @ui_reactive.use_signal(false)
    let item_node = render_item(idx, opt_val, opt_label, opt_dis, opt_focused)
    let _ = @ui_reactive.use_effect(fn() {
      let is_sel = selected.get() == opt_val
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if opt_dis {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if is_sel {
        bits = bits |
          @ui_protocol.A11Y_STATE_CHECKED |
          @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(item_node.id(), {
        role: Some(@ui_protocol.A11yRole::RadioButton),
        label: Some(opt_label),
        value: Some(opt_val),
        description: None,
        state_bits: Some(bits),
      })
    })
    if !opt_dis {
      let hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => select_idx(idx)
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_SPACE ||
              key_code == @ui_protocol.KEY_ENTER {
              select_idx(idx)
            } else if key_code == @ui_protocol.KEY_DOWN ||
              key_code == @ui_protocol.KEY_RIGHT {
              select_idx(roving_next_enabled(idx, n, 1, is_opt_dis))
            } else if key_code == @ui_protocol.KEY_UP ||
              key_code == @ui_protocol.KEY_LEFT {
              select_idx(roving_next_enabled(idx, n, -1, is_opt_dis))
            } else if key_code == @ui_protocol.KEY_HOME {
              for k in 0..<n {
                if !is_opt_dis(k) {
                  select_idx(k)
                  break
                }
              }
            } else if key_code == @ui_protocol.KEY_END {
              let mut k = n - 1
              while k >= 0 {
                if !is_opt_dis(k) {
                  select_idx(k)
                  break
                }
                k = k - 1
              }
            }
          @ui_protocol.EventFrame::Focus(focused=is_foc) =>
            opt_focused.set(is_foc)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        item_node.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_node.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_node.id(),
        @ui_protocol.EventKind::FocusChange,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    item_nodes.push(item_node)
  }
  let group = render_group(item_nodes)
  @ui_protocol.emit_set_semantics(group.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::RadioGroup),
  })
  group
}

///|
fn base_clamp_f32(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn base_snap_slider_value(
  raw : Float,
  min : Float,
  max : Float,
  step : Float,
) -> Float {
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let clamped = base_clamp_f32(raw, lo, hi)
  if step <= (0.0 : Float) {
    return clamped
  }
  let steps = ((clamped - lo) / step + (0.5 : Float)).to_int()
  base_clamp_f32(lo + Float::from_int(steps) * step, lo, hi)
}

///|
fn base_parse_float_simple(s : String) -> Float? {
  let trimmed = s.trim()
  if trimmed.length() == 0 {
    return None
  }
  let mut sign : Double = 1.0
  let mut i = 0
  let chars = trimmed.to_array()
  if chars[0] == '-' {
    sign = -1.0
    i = 1
  } else if chars[0] == '+' {
    i = 1
  }
  if i >= chars.length() {
    return None
  }
  let mut int_part : Double = 0.0
  let mut frac_part : Double = 0.0
  let mut frac_scale : Double = 1.0
  let mut seen_dot = false
  let mut seen_digit = false
  while i < chars.length() {
    let ch = chars[i]
    if ch >= '0' && ch <= '9' {
      seen_digit = true
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_scale = frac_scale * 10.0
        frac_part = frac_part + d / frac_scale
      } else {
        int_part = int_part * 10.0 + d
      }
    } else if ch == '.' && !seen_dot {
      seen_dot = true
    } else {
      return None
    }
    i = i + 1
  }
  if !seen_digit {
    None
  } else {
    Some(Float::from_double(sign * (int_part + frac_part)))
  }
}

///|
fn base_format_slider_value(v : Float) -> String {
  let rounded = (v +
  (if v >= (0.0 : Float) { (0.5 : Float) } else { (-0.5 : Float) })).to_int()
  let diff = v - Float::from_int(rounded)
  let abs_diff = if diff < (0.0 : Float) { -diff } else { diff }
  if abs_diff < (0.005 : Float) {
    rounded.to_string()
  } else {
    let scaled = (v * (100.0 : Float) +
    (if v >= (0.0 : Float) { (0.5 : Float) } else { (-0.5 : Float) })).to_int()
    let whole = scaled / 100
    let rem = scaled % 100
    let abs_rem = if rem < 0 { -rem } else { rem }
    if abs_rem < 10 {
      "\{whole}.0\{abs_rem}"
    } else {
      "\{whole}.\{abs_rem}"
    }
  }
}

///|
/// Reactive state bundle passed to `headless_slider`'s `render` callback.
pub struct HeadlessSliderState {
  value : @ui_reactive.Signal[Float]
  hovered : @ui_reactive.Signal[Bool]
  focused : @ui_reactive.Signal[Bool]
  dragging : @ui_reactive.Signal[Bool]
  min : Float
  max : Float
  step : Float
  vertical : Bool
  disabled : Bool
  thumb_size : Float
  fallback_length : Float
  use_measured_length : Bool
  priv rect_ref : Ref[@ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]?]
  priv on_change : (Float) -> Unit
}

///|
/// Normalized `[0.0, 1.0]` ratio for an arbitrary numeric value on this slider.
pub fn HeadlessSliderState::ratio_of(
  self : HeadlessSliderState,
  v : Float,
) -> Float {
  let span = if self.max - self.min > (0.0001 : Float) {
    self.max - self.min
  } else {
    (1.0 : Float)
  }
  base_clamp_f32((v - self.min) / span, 0.0, 1.0)
}

///|
/// Reactive `[0.0, 1.0]` ratio of the current `value.get()`.
pub fn HeadlessSliderState::ratio(self : HeadlessSliderState) -> Float {
  self.ratio_of(self.value.get())
}

///|
/// Effective reactive track length in pixels (reads measured node rect when
/// `use_measured_length=true`).
pub fn HeadlessSliderState::length(self : HeadlessSliderState) -> Float {
  if self.use_measured_length && !self.vertical {
    match self.rect_ref.val {
      Some(rect_sig) => {
        let rw = rect_sig.get().width
        if rw > self.thumb_size {
          rw
        } else {
          self.fallback_length
        }
      }
      None => self.fallback_length
    }
  } else {
    self.fallback_length
  }
}

///|
/// Untracked effective track length in pixels for pointer event handlers.
pub fn HeadlessSliderState::length_peek(self : HeadlessSliderState) -> Float {
  if self.use_measured_length && !self.vertical {
    match self.rect_ref.val {
      Some(rect_sig) => {
        let rw = rect_sig.peek().width
        if rw > self.thumb_size {
          rw
        } else {
          self.fallback_length
        }
      }
      None => self.fallback_length
    }
  } else {
    self.fallback_length
  }
}

///|
/// Snap, clamp, and commit a new slider value.
pub fn HeadlessSliderState::commit(
  self : HeadlessSliderState,
  raw : Float,
) -> Unit {
  if self.disabled {
    return
  }
  let next = base_snap_slider_value(raw, self.min, self.max, self.step)
  self.value.set(next)
  (self.on_change)(next)
}

///|
/// Zero-style headless single-value slider primitive managing `A11yRole::Slider`,
/// pointer click/drag, keyboard `Arrow`/`Home`/`End`, semantic `TextInput` (`SetValue`),
/// hover, focus, and drag state.
pub fn headless_slider(
  value : @ui_reactive.Signal[Float],
  min~ : Float = 0.0,
  max~ : Float = 100.0,
  step~ : Float = 1.0,
  vertical~ : Bool = false,
  thumb_size~ : Float = 16.0,
  fallback_length~ : Float = 220.0,
  use_measured_length~ : Bool = false,
  label~ : String = "Slider",
  disabled~ : Bool = false,
  on_change~ : (Float) -> Unit = fn(_) {  },
  on_drag_change~ : (Bool) -> Unit = fn(_) {  },
  render~ : (HeadlessSliderState) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let span = if hi - lo > (0.0001 : Float) { hi - lo } else { (1.0 : Float) }
  let half_thumb = thumb_size * (0.5 : Float)
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let dragging = @ui_reactive.use_signal(false)
  let rect_ref : Ref[@ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]?] = Ref(None)
  let state : HeadlessSliderState = {
    value,
    hovered,
    focused,
    dragging,
    min: lo,
    max: hi,
    step,
    vertical,
    disabled,
    thumb_size,
    fallback_length,
    use_measured_length,
    rect_ref,
    on_change,
  }
  let node = render(state)
  if use_measured_length && !vertical {
    rect_ref.val = Some(@ui_dsl.use_node_rect(node))
  }
  let _ = @ui_reactive.use_effect(fn() {
    let cur = value.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::Slider),
      label: Some(label),
      value: Some(base_format_slider_value(cur)),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let pointer_down_handled : Ref[Bool] = Ref(false)
    let from_local = fn(lx : Float, ly : Float) {
      let len = state.length_peek()
      let travel = if len > thumb_size {
        len - thumb_size
      } else {
        (1.0 : Float)
      }
      let frac = if vertical {
        base_clamp_f32((1.0 : Float) - (ly - half_thumb) / travel, 0.0, 1.0)
      } else {
        base_clamp_f32((lx - half_thumb) / travel, 0.0, 1.0)
      }
      state.commit(lo + frac * span)
    }
    let eff_step = if step > (0.0 : Float) {
      step
    } else {
      span * (0.05 : Float)
    }
    let set_drag = fn(active : Bool) {
      dragging.set(active)
      on_drag_change(active)
    }
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          local_y~,
          ..
        ) => {
          pointer_down_handled.val = true
          set_drag(true)
          from_local(local_x, local_y)
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) => if dragging.peek() { from_local(local_x, local_y) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => set_drag(false)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          ..
        ) =>
          if pointer_down_handled.val {
            pointer_down_handled.val = false
          } else {
            from_local(local_x, local_y)
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_RIGHT ||
            key_code == @ui_protocol.KEY_UP {
            state.commit(value.peek() + eff_step)
          } else if key_code == @ui_protocol.KEY_LEFT ||
            key_code == @ui_protocol.KEY_DOWN {
            state.commit(value.peek() - eff_step)
          } else if key_code == @ui_protocol.KEY_HOME {
            state.commit(lo)
          } else if key_code == @ui_protocol.KEY_END {
            state.commit(hi)
          }
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if base_parse_float_simple(content) is Some(parsed) {
            state.commit(parsed)
          }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerMove,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::TextInput,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }
  node
}

///|
/// Reactive state bundle passed to `headless_range_slider`'s `render` callback.
pub struct HeadlessRangeSliderState {
  value : @ui_reactive.Signal[(Float, Float)]
  hovered : @ui_reactive.Signal[Bool]
  focused : @ui_reactive.Signal[Bool]
  dragging : @ui_reactive.Signal[Bool]
  min : Float
  max : Float
  step : Float
  disabled : Bool
  thumb_size : Float
  track_length : Float
}

///|
/// Normalized `[0.0, 1.0]` ratio for a numeric value on this range slider.
pub fn HeadlessRangeSliderState::ratio_of(
  self : HeadlessRangeSliderState,
  v : Float,
) -> Float {
  let span = if self.max - self.min > (0.0001 : Float) {
    self.max - self.min
  } else {
    (1.0 : Float)
  }
  base_clamp_f32((v - self.min) / span, 0.0, 1.0)
}

///|
/// Zero-style headless dual-thumb range slider primitive with crossover-safe dragging,
/// keyboard `Arrow`/`Home`/`End`, `FocusChange`, hover state, and `A11yRole::Slider`.
pub fn headless_range_slider(
  value : @ui_reactive.Signal[(Float, Float)],
  min~ : Float = 0.0,
  max~ : Float = 100.0,
  step~ : Float = 1.0,
  thumb_size~ : Float = 16.0,
  track_length~ : Float = 240.0,
  label~ : String = "Range Slider",
  disabled~ : Bool = false,
  on_change~ : ((Float, Float)) -> Unit = fn(_) {  },
  render~ : (HeadlessRangeSliderState) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let span = if hi - lo > (0.0001 : Float) { hi - lo } else { (1.0 : Float) }
  let half = thumb_size * (0.5 : Float)
  let travel = if track_length > thumb_size {
    track_length - thumb_size
  } else {
    (1.0 : Float)
  }
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let dragging = @ui_reactive.use_signal(false)
  let state : HeadlessRangeSliderState = {
    value,
    hovered,
    focused,
    dragging,
    min: lo,
    max: hi,
    step,
    disabled,
    thumb_size,
    track_length,
  }
  let rail = render(state)
  let _ = @ui_reactive.use_effect(fn() {
    let (a, b) = value.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    @ui_protocol.emit_set_semantics(rail.id(), {
      role: Some(@ui_protocol.A11yRole::Slider),
      label: Some(label),
      value: Some(
        "\{base_format_slider_value(a)} - \{base_format_slider_value(b)}",
      ),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let active_thumb : Ref[Int32] = Ref(0)
    let pointer_down_handled : Ref[Bool] = Ref(false)
    let eff_step = if step > (0.0 : Float) {
      step
    } else {
      span * (0.05 : Float)
    }
    let apply_x = fn(lx : Float, pick_nearest : Bool) {
      let frac = base_clamp_f32((lx - half) / travel, 0.0, 1.0)
      let snapped = base_snap_slider_value(lo + frac * span, lo, hi, step)
      let (a, b) = value.peek()
      if pick_nearest || active_thumb.val == 0 {
        if (snapped - a).abs() <= (snapped - b).abs() {
          active_thumb.val = 1
        } else {
          active_thumb.val = 2
        }
      }
      let next = if active_thumb.val == 1 {
        if snapped <= b {
          (snapped, b)
        } else {
          active_thumb.val = 2
          (b, snapped)
        }
      } else if snapped >= a {
        (a, snapped)
      } else {
        active_thumb.val = 1
        (snapped, a)
      }
      value.set(next)
      on_change(next)
    }
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          ..
        ) => {
          pointer_down_handled.val = true
          dragging.set(true)
          apply_x(local_x, true)
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          ..
        ) => if dragging.peek() { apply_x(local_x, false) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => {
          dragging.set(false)
          active_thumb.val = 0
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          ..
        ) =>
          if pointer_down_handled.val {
            pointer_down_handled.val = false
          } else {
            apply_x(local_x, true)
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) => {
          let (a, b) = value.peek()
          if key_code == @ui_protocol.KEY_RIGHT ||
            key_code == @ui_protocol.KEY_UP {
            let nb = base_snap_slider_value(b + eff_step, lo, hi, step)
            let next = (a, if nb >= a { nb } else { a })
            value.set(next)
            on_change(next)
          } else if key_code == @ui_protocol.KEY_LEFT ||
            key_code == @ui_protocol.KEY_DOWN {
            let na = base_snap_slider_value(a - eff_step, lo, hi, step)
            let next = (if na <= b { na } else { b }, b)
            value.set(next)
            on_change(next)
          } else if key_code == @ui_protocol.KEY_HOME {
            value.set((lo, b))
            on_change((lo, b))
          } else if key_code == @ui_protocol.KEY_END {
            value.set((a, hi))
            on_change((a, hi))
          }
        }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::PointerEnter,
      hid,
    )
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::PointerLeave,
      hid,
    )
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::FocusChange,
      hid,
    )
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::PointerDown,
      hid,
    )
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::PointerMove,
      hid,
    )
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::PointerUp,
      hid,
    )
    @ui_protocol.emit_bind_event(rail.id(), @ui_protocol.EventKind::Click, hid)
    @ui_protocol.emit_bind_event(
      rail.id(),
      @ui_protocol.EventKind::KeyDown,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  rail
}

///|
/// Zero-style single disclosure primitive managing expanded state, `A11yRole::Button`
/// with reactive `A11Y_STATE_EXPANDED`, `Click`/`Enter`/`Space` toggling, and hover.
pub fn headless_disclosure(
  expanded? : @ui_reactive.Signal[Bool],
  default_expanded~ : Bool = false,
  label~ : String = "Details",
  disabled~ : Bool = false,
  on_change? : (Bool) -> Unit,
  render_trigger~ : (
    @ui_reactive.Signal[Bool],
    @ui_reactive.Signal[Bool],
    () -> Unit,
  ) -> @ui_dsl.Node,
  render_content~ : (@ui_reactive.Signal[Bool]) -> @ui_dsl.Node,
  render_container~ : (@ui_dsl.Node, @ui_dsl.Node) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let exp_sig = match expanded {
    Some(s) => s
    None => @ui_reactive.use_signal(default_expanded)
  }
  let hovered = @ui_reactive.use_signal(false)
  let toggle = fn() {
    if disabled {
      return
    }
    let next = !exp_sig.peek()
    exp_sig.set(next)
    if on_change is Some(cb) {
      cb(next)
    }
  }
  let trigger = render_trigger(exp_sig, hovered, toggle)
  let _ = @ui_reactive.use_effect(fn() {
    let is_open = exp_sig.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(label),
      value: Some(if is_open { "expanded" } else { "collapsed" }),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          toggle()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ENTER ||
          key_code == @ui_protocol.KEY_SPACE => toggle()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  let content = render_content(exp_sig)
  render_container(trigger, content)
}

///|
/// Item metadata descriptor for `headless_collapse`.
pub(all) struct HeadlessCollapseItem {
  id : String
  label : String
  disabled : Bool
}

///|
/// Zero-style multi-panel collapse / accordion primitive supporting multi-open or
/// exclusive `accordion=true`, per-panel disabled state, `A11yRole::Button` +
/// reactive `A11Y_STATE_EXPANDED`, `Click`/`Enter`/`Space`, and hover tracking.
/// `render_item` returns `(header_node, panel_node)` so headless behavior attaches
/// directly to `header_node` while callers retain full layout control over `panel_node`.
pub fn headless_collapse(
  items : Array[HeadlessCollapseItem],
  expanded? : @ui_reactive.Signal[Array[String]],
  accordion~ : Bool = false,
  on_change? : (Array[String]) -> Unit,
  render_item~ : (
    Int32,
    HeadlessCollapseItem,
    () -> Bool,
    @ui_reactive.Signal[Bool],
    () -> Unit,
  ) -> (@ui_dsl.Node, @ui_dsl.Node),
  render_group~ : (Array[@ui_dsl.Node]) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let exp_sig = match expanded {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let toggle_panel = fn(id : String) {
    let cur = exp_sig.peek()
    let is_open = cur.contains(id)
    let next : Array[String] = if is_open {
      let out : Array[String] = []
      for x in cur {
        if x != id {
          out.push(x)
        }
      }
      out
    } else if accordion {
      [id]
    } else {
      let out = cur.copy()
      out.push(id)
      out
    }
    exp_sig.set(next)
    if on_change is Some(cb) {
      cb(next)
    }
  }
  let panel_nodes : Array[@ui_dsl.Node] = Array(capacity=items.length())
  for i in 0..<items.length() {
    let item = items[i]
    let pid = item.id
    let is_disabled = item.disabled
    let is_open = fn() { exp_sig.get().contains(pid) }
    let hovered = @ui_reactive.use_signal(false)
    let do_toggle = fn() { if !is_disabled { toggle_panel(pid) } }
    let (header, panel_node) = render_item(i, item, is_open, hovered, do_toggle)
    let _ = @ui_reactive.use_effect(fn() {
      let open_now = is_open()
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if is_disabled {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if open_now {
        bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
      }
      @ui_protocol.emit_set_semantics(header.id(), {
        role: Some(@ui_protocol.A11yRole::Button),
        label: Some(item.label),
        value: Some(if open_now { "expanded" } else { "collapsed" }),
        description: None,
        state_bits: Some(bits),
      })
    })
    if !is_disabled {
      let hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => hovered.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => hovered.set(false)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => do_toggle()
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE => do_toggle()
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        header.id(),
        @ui_protocol.EventKind::PointerEnter,
        hid,
      )
      @ui_protocol.emit_bind_event(
        header.id(),
        @ui_protocol.EventKind::PointerLeave,
        hid,
      )
      @ui_protocol.emit_bind_event(
        header.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
      @ui_protocol.emit_bind_event(
        header.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    panel_nodes.push(panel_node)
  }
  render_group(panel_nodes)
}

///|
/// Reactive state bundle passed to `headless_combobox`'s `render_input` and `render_popup`.
pub struct HeadlessComboboxState {
  value : @ui_reactive.Signal[String]
  open : @ui_reactive.Signal[Bool]
  highlighted_index : @ui_reactive.Signal[Int32]
  suggestions : @ui_reactive.Memo[Array[String]]
  disabled : Bool
  priv on_change : (String) -> Unit
  priv on_select : (String) -> Unit
}

///|
/// Commit a selected suggestion string and close the popup.
pub fn HeadlessComboboxState::commit(
  self : HeadlessComboboxState,
  pick : String,
) -> Unit {
  if self.disabled {
    return
  }
  self.value.set(pick)
  (self.on_change)(pick)
  (self.on_select)(pick)
  self.open.set(false)
  self.highlighted_index.set(-1)
}

///|
/// Notify combobox of user text input changes and open suggestions when non-empty.
pub fn HeadlessComboboxState::handle_input(
  self : HeadlessComboboxState,
  next : String,
) -> Unit {
  if self.disabled {
    return
  }
  (self.on_change)(next)
  self.highlighted_index.set(-1)
  if !next.is_empty() {
    self.open.set(true)
  }
}

///|
/// Commit highlighted suggestion (or first suggestion, or raw input) on Enter submit.
pub fn HeadlessComboboxState::submit(
  self : HeadlessComboboxState,
  raw : String,
) -> Unit {
  if self.disabled {
    return
  }
  let opts = self.suggestions.peek()
  let hi = self.highlighted_index.peek()
  if hi >= 0 && hi < opts.length() {
    self.commit(opts[hi])
  } else if !opts.is_empty() {
    self.commit(opts[0])
  } else {
    (self.on_select)(raw)
    self.open.set(false)
  }
}

///|
/// Close the combobox popup and reset highlight index.
pub fn HeadlessComboboxState::close(self : HeadlessComboboxState) -> Unit {
  self.open.set(false)
  self.highlighted_index.set(-1)
}

///|
/// Zero-style headless combobox / autocomplete primitive wiring `A11yRole::ComboBox`,
/// reactive `A11Y_STATE_EXPANDED`, `ArrowUp`/`ArrowDown`/`Escape` navigation,
/// click-outside backdrop dismissal, anchor measurement, and lazy popup mounting.
pub fn headless_combobox(
  value : @ui_reactive.Signal[String],
  get_options : (String) -> Array[String],
  label~ : String = "",
  disabled~ : Bool = false,
  backdrop_z_index~ : Int32 = 688,
  exit_transition? : @ui_protocol.Transition,
  exit_opacity~ : Float = 0.0,
  exit_ty~ : Float = -4.0,
  on_change~ : (String) -> Unit = fn(_) {  },
  on_select~ : (String) -> Unit = fn(_) {  },
  test_id? : String,
  render_input~ : (HeadlessComboboxState) -> @ui_dsl.Node,
  render_popup~ : (
    HeadlessComboboxState,
    @ui_reactive.ReadonlySignal[@ui_dsl.NodeRect],
  ) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let open = @ui_reactive.use_signal(false)
  let highlighted_index = @ui_reactive.use_signal(-1)
  let suggestions = @ui_reactive.use_memo(fn() { get_options(value.get()) })
  let state : HeadlessComboboxState = {
    value,
    open,
    highlighted_index,
    suggestions,
    disabled,
    on_change,
    on_select,
  }
  let input_node = render_input(state)
  let wrapper = @ui_dsl.column(
    position=@ui_protocol.PositionMode::Relative,
    test_id?,
    children=[input_node],
  )
  let trig_rect = @ui_dsl.use_node_rect(wrapper)
  let _ = @ui_reactive.use_effect(fn() {
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if open.get() && !suggestions.get().is_empty() {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(wrapper.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: Some(value.get()),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(true)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) => {
          let opts = suggestions.peek()
          let n = opts.length()
          if key_code == @ui_protocol.KEY_ESCAPE {
            state.close()
          } else if key_code == @ui_protocol.KEY_DOWN && n > 0 {
            open.set(true)
            let cur = highlighted_index.peek()
            highlighted_index.set(if cur < 0 { 0 } else { (cur + 1) % n })
          } else if key_code == @ui_protocol.KEY_UP && n > 0 {
            open.set(true)
            let cur = highlighted_index.peek()
            highlighted_index.set(if cur <= 0 { n - 1 } else { cur - 1 })
          }
        }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      wrapper.id(),
      @ui_protocol.EventKind::Click,
      hid,
    )
    @ui_protocol.emit_bind_event(
      wrapper.id(),
      @ui_protocol.EventKind::KeyDown,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  let bd_tid = match test_id {
    Some(p) => Some("\{p}-backdrop")
    None => Some("auto-complete-backdrop")
  }
  let backdrop = @ui_dsl.show(
    fn() { open.get() && !suggestions.get().is_empty() },
    fn() {
      let bd = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        right=0.0,
        top=0.0,
        bottom=0.0,
        z_index=backdrop_z_index,
        test_id?=bd_tid,
        children=[],
      )
      let bd_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) {
          state.close()
        }
      })
      @ui_protocol.emit_bind_event(
        bd.id(),
        @ui_protocol.EventKind::Click,
        bd_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
      bd
    },
  )
  let popup = @ui_dsl.show(
    fn() { open.get() && !suggestions.get().is_empty() },
    exit_transition?,
    exit_opacity~,
    exit_ty~,
    fn() { render_popup(state, trig_rect) },
  )
  @ui_dsl.group(children=[wrapper, backdrop, popup])
}

///|
/// Zero-style headless tooltip primitive managing hover (`delay_ms` timer) + keyboard
/// focus (`FocusChange`) visibility, `Escape` dismissal, memoized popup dimensions,
/// viewport-clamped 12-way `compute_floating_position`, and reactive `resolved_placement`.
pub fn headless_tooltip(
  placement~ : FloatingPlacement = FloatingPlacement::Top,
  offset~ : Float = 8.0,
  padding~ : Float = 8.0,
  flip~ : Bool = true,
  shift~ : Bool = true,
  delay_ms~ : Float = 0.0,
  fallback_width~ : Float = 120.0,
  fallback_height~ : Float = 32.0,
  z_index~ : Int32 = 800,
  exit_transition? : @ui_protocol.Transition,
  exit_opacity~ : Float = 0.0,
  exit_ty~ : Float = 4.0,
  on_position_computed? : (FloatingPosition, @ui_dsl.NodeRect, Float, Float) -> Unit,
  test_id? : String,
  render_trigger~ : (@ui_reactive.Signal[Bool]) -> @ui_dsl.Node,
  render_content~ : (@ui_reactive.Signal[FloatingPlacement]) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let visible = @ui_reactive.use_signal(false)
  let trigger = render_trigger(visible)
  let wrapper = @ui_dsl.column(test_id?, children=[trigger])
  let pending : Ref[Bool] = Ref(false)
  let elapsed : Ref[Double] = Ref(0.0)
  let timer_on : Ref[Bool] = Ref(false)
  let cancel_delay = fn() {
    pending.val = false
    elapsed.val = 0.0
    if timer_on.val {
      timer_on.val = false
      @ui_protocol.end_frame_timer()
    }
  }
  if delay_ms > (0.0 : Float) {
    @ui_dsl.on_frame_step(fn(dt_ms) {
      if !pending.val || dt_ms <= 0.0 {
        return
      }
      elapsed.val = elapsed.val + dt_ms
      if elapsed.val >= delay_ms.to_double() {
        cancel_delay()
        visible.set(true)
      }
    })
  }
  let hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        ..
      ) =>
        if delay_ms > (0.0 : Float) {
          pending.val = true
          elapsed.val = 0.0
          if !timer_on.val {
            timer_on.val = true
            @ui_protocol.begin_frame_timer()
          }
        } else {
          visible.set(true)
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        ..
      ) => {
        cancel_delay()
        visible.set(false)
      }
      @ui_protocol.EventFrame::Focus(focused=is_foc) =>
        if is_foc {
          visible.set(true)
        } else {
          cancel_delay()
          visible.set(false)
        }
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ESCAPE => {
        cancel_delay()
        visible.set(false)
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    wrapper.id(),
    @ui_protocol.EventKind::PointerEnter,
    hid,
  )
  @ui_protocol.emit_bind_event(
    wrapper.id(),
    @ui_protocol.EventKind::PointerLeave,
    hid,
  )
  @ui_protocol.emit_bind_event(
    wrapper.id(),
    @ui_protocol.EventKind::FocusChange,
    hid,
  )
  @ui_protocol.emit_bind_event(
    wrapper.id(),
    @ui_protocol.EventKind::KeyDown,
    hid,
  )
  @ui_reactive.on_cleanup(fn() {
    cancel_delay()
    @ui_protocol.unregister_handler(hid)
  })
  let rect_sig = @ui_dsl.use_node_rect(wrapper)
  let tip_host = @ui_dsl.show(
    fn() { visible.get() },
    exit_transition?,
    exit_opacity~,
    exit_ty~,
    fn() {
      let resolved_placement = @ui_reactive.use_signal(placement)
      let tip = render_content(resolved_placement)
      let tip_rect_sig = @ui_dsl.use_node_rect(tip)
      let tip_size = @ui_reactive.use_memo(fn() {
        let tr = tip_rect_sig.get()
        (
          if tr.width > (1.0 : Float) {
            tr.width
          } else {
            fallback_width
          },
          if tr.height > (1.0 : Float) {
            tr.height
          } else {
            fallback_height
          },
        )
      })
      @ui_dsl.bind_layout_style(tip, fn() {
        let r = rect_sig.get()
        let (tip_w, tip_h) = tip_size.get()
        let (vp_w_raw, vp_h_raw) = @ui_protocol.viewport_size()
        let vp_w = if vp_w_raw > (0.0 : Float) {
          vp_w_raw
        } else {
          (1280.0 : Float)
        }
        let vp_h = if vp_h_raw > (0.0 : Float) {
          vp_h_raw
        } else {
          (720.0 : Float)
        }
        let pos = compute_floating_position(
          anchor=r,
          floating_width=tip_w,
          floating_height=tip_h,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement~,
          offset~,
          padding~,
          flip~,
          shift~,
        )
        if resolved_placement.peek() != pos.placement {
          resolved_placement.set(pos.placement)
        }
        if on_position_computed is Some(cb) {
          cb(pos, r, tip_w, tip_h)
        }
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
          z_index: Some(z_index),
        }
      })
      tip
    },
  )
  @ui_dsl.group(children=[wrapper, tip_host])
}
