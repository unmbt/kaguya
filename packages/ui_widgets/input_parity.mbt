///|
/// Phase 21D (`REQ-KGY-UI-10`) Naive UI Data Input Parity Widgets:
/// `auto_complete`, `checkbox_group`, `radio_button_group`, `range_slider`,
/// `date_range_picker`, `datetime_range_picker`, `tree_select`,
/// `dynamic_input`, and `dynamic_tags`.

///|
fn resolve_form_control(
  size : @ui_dsl.ControlSize?,
  status : InputStatus?,
  disabled : Bool,
) -> (@ui_dsl.ControlSize, () -> InputStatus, Bool) {
  let ctx = @ui_dsl.use_form_control_context()
  let eff_size = match size {
    Some(s) => s
    None =>
      match ctx {
        Some(c) => c.size
        None => @ui_dsl.ControlSize::Medium
      }
  }
  let eff_disabled = disabled ||
    (match ctx {
      Some(c) => c.disabled
      None => false
    })
  let eff_status = fn() -> InputStatus {
    match status {
      Some(st) => st
      None =>
        match ctx {
          Some(c) =>
            match (c.status)() {
              @ui_dsl.FormStatus::Default => InputStatus::Default
              @ui_dsl.FormStatus::Warning => InputStatus::Warning
              @ui_dsl.FormStatus::Error => InputStatus::Error
            }
          None => InputStatus::Default
        }
    }
  }
  (eff_size, eff_status, eff_disabled)
}

///|
fn control_size_to_input_size(sz : @ui_dsl.ControlSize) -> InputSize {
  match sz {
    Tiny => InputSize::Tiny
    Small => InputSize::Small
    Medium => InputSize::Medium
    Large => InputSize::Large
  }
}

///|
/// Naive UI `NAutoComplete`: text input with a viewport-clamped `Fixed` floating
/// suggestion menu generated dynamically from `get_options(current_text)`, with
/// `ArrowUp`/`ArrowDown`/`Enter`/`Escape` keyboard navigation, reactive theme, and A11y.
pub fn auto_complete(
  value : @ui_reactive.Signal[String],
  get_options : (String) -> Array[String],
  placeholder~ : String = "Type to search...",
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  clearable~ : Bool = true,
  disabled~ : Bool = false,
  width~ : Float = 240.0,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
  on_select~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (eff_size, eff_status, eff_disabled) = resolve_form_control(
    size, status, disabled,
  )
  let base_tid = match test_id {
    Some(tid) => tid
    None => "auto-complete"
  }
  let box_w = if width < (100.0 : Float) { (100.0 : Float) } else { width }
  @ui_base.headless_combobox(
    value,
    get_options,
    label=placeholder,
    disabled=eff_disabled,
    backdrop_z_index=688,
    exit_transition=fw_popup_exit_transition(),
    exit_opacity=0.0,
    exit_ty=-4.0,
    on_change~,
    on_select~,
    test_id?,
    render_input=fn(cb) {
      text_input(
        value,
        placeholder~,
        size=control_size_to_input_size(eff_size),
        status=@ui_reactive.untracked(eff_status),
        clearable~,
        disabled=eff_disabled,
        width=@ui_protocol.Size::Px(box_w),
        test_id="\{base_tid}-input",
        on_input=fn(v) { cb.handle_input(v) },
        on_submit=fn(v) { cb.submit(v) },
      )
    },
    render_popup=fn(cb, trig_rect) {
      let rows = @ui_dsl.for_each(
        fn() {
          let arr = cb.suggestions.get()
          let out : Array[(Int32, String)] = Array(capacity=arr.length())
          for i in 0..<arr.length() {
            out.push((i, arr[i]))
          }
          out
        },
        key=fn(pair) { pair.1 },
        fn(pair) {
          let (idx, opt) = pair
          let hov = @ui_reactive.use_signal(false)
          let lbl = @ui_dsl.text(
            opt,
            size=13.5,
            color=@ui_dsl.use_theme_peek().text_primary,
          )
          @ui_dsl.bind_text_style(lbl, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 13.5,
              weight: @ui_protocol.FontWeight::Regular,
              color: t.text_primary,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          let row_node = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 7.0),
              @ui_dsl.radius(5.0),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.bg_dyn(fn() {
                if hov.get() || cb.highlighted_index.get() == idx {
                  @ui_dsl.use_theme().bg_surface_secondary
                } else {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                }
              }),
            ]),
            test_id="\{base_tid}-option-\{opt}",
            children=[lbl],
          )
          @ui_protocol.emit_set_semantics(row_node.id(), {
            role: Some(@ui_protocol.A11yRole::MenuItem),
            label: Some(opt),
            value: Some(opt),
            description: None,
            state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
          })
          let row_hid = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerEnter,
                ..
              ) => {
                hov.set(true)
                cb.highlighted_index.set(idx)
              }
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerLeave,
                ..
              ) => hov.set(false)
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::Click,
                ..
              ) => cb.commit(opt)
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            row_node.id(),
            @ui_protocol.EventKind::PointerEnter,
            row_hid,
          )
          @ui_protocol.emit_bind_event(
            row_node.id(),
            @ui_protocol.EventKind::PointerLeave,
            row_hid,
          )
          @ui_protocol.emit_bind_event(
            row_node.id(),
            @ui_protocol.EventKind::Click,
            row_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(row_hid)
          })
          row_node
        },
        gap=2.0,
      )
      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=40.0,
        z_index=690,
        width=@ui_protocol.Size::Px(box_w),
        padding=@ui_protocol.Edge::all(4.0),
        style=@ui_dsl.Style::of([
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=8.0,
              blur=20.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.24),
            ),
          ),
        ]),
        test_id="\{base_tid}-menu",
        children=[
          @ui_dsl.scroll_container(
            style=@ui_dsl.Style::of([
              @ui_dsl.max_height(@ui_protocol.Size::Px(220.0)),
            ]),
            width=@ui_protocol.Size::Fill,
            children=[rows],
          ),
        ],
      )
      @ui_protocol.emit_set_semantics(panel.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(placeholder),
      })
      @ui_dsl.bind_layout_style(panel, fn() {
        let r = trig_rect.get()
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
        let pos = @ui_base.compute_floating_position(
          anchor=r,
          floating_width=box_w,
          floating_height=180.0,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement=@ui_base.FloatingPlacement::BottomStart,
          offset=6.0,
        )
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
        }
      })
      panel
    },
  )
}

///|
/// Naive UI `NCheckboxGroup`: controlled multi-selection checkbox group supporting
/// optional `min`/`max` selection bounds, `FormControlContext`, and per-item `disabled_values`.
pub fn checkbox_group(
  selected : @ui_reactive.Signal[Array[String]],
  options : Array[(String, String)],
  min? : Int32,
  max? : Int32,
  direction~ : @ui_protocol.Direction = @ui_protocol.Direction::Row,
  disabled~ : Bool = false,
  disabled_values~ : Array[String] = [],
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let nodes : Array[@ui_dsl.Node] = []
  for opt in options {
    let (val, lbl) = opt
    let item_checked = @ui_reactive.use_signal(selected.peek().contains(val))
    let _ = @ui_reactive.use_effect(fn() {
      let now = selected.get().contains(val)
      if item_checked.peek() != now {
        item_checked.set(now)
      }
    })
    let item_dis = eff_disabled || disabled_values.contains(val)
    let item_tid = test_id.map(fn(p) { "\{p}-\{val}" })
    let cb = checkbox(
      item_checked,
      label=lbl,
      disabled=item_dis,
      test_id?=item_tid,
      on_change=fn(want) {
        let cur = selected.peek()
        let has = cur.contains(val)
        if want && !has {
          let allowed = match max {
            Some(lim) => cur.length() < lim
            None => true
          }
          if allowed {
            let next = cur.copy()
            next.push(val)
            selected.set(next)
            on_change(next)
          } else {
            item_checked.set(false)
          }
        } else if !want && has {
          let allowed = match min {
            Some(lim) => cur.length() > lim
            None => true
          }
          if allowed {
            let next : Array[String] = []
            for x in cur {
              if x != val {
                next.push(x)
              }
            }
            selected.set(next)
            on_change(next)
          } else {
            item_checked.set(true)
          }
        }
      },
    )
    nodes.push(cb)
  }
  let group = match direction {
    @ui_protocol.Direction::Row =>
      @ui_dsl.row(
        gap=14.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        test_id?,
        children=nodes,
      )
    @ui_protocol.Direction::Column =>
      @ui_dsl.column(gap=8.0, test_id?, children=nodes)
  }
  @ui_dsl.with_semantics(group, role=@ui_protocol.A11yRole::Group)
}

///|
/// Naive UI `NRadioGroup` + `NRadioButton`: segmented button-style radio bar layered
/// on `@ui_base.headless_radio_group` with unified `ControlSize`, `FormControlContext`,
/// per-item `disabled_values`, and disabled-skipping roving keyboard navigation.
pub fn radio_button_group(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  size? : @ui_dsl.ControlSize,
  disabled~ : Bool = false,
  disabled_values~ : Array[String] = [],
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (eff_size, _, eff_disabled) = resolve_form_control(size, None, disabled)
  let t0 = @ui_dsl.use_theme_peek()
  let btn_h = eff_size.height(t0)
  let font_sz = eff_size.font_size(t0)
  let pad_x = eff_size.padding_x()
  let rad = eff_size.radius(t0)
  @ui_base.headless_radio_group(
    selected,
    options,
    disabled=eff_disabled,
    disabled_values~,
    on_change~,
    render_item=fn(_idx, opt_val, opt_label, opt_dis, focused) {
      let txt = @ui_dsl.text(
        opt_label,
        size=font_sz,
        weight=@ui_protocol.FontWeight::Medium,
        color=if selected.peek() == opt_val {
          t0.accent_primary
        } else {
          t0.text_primary
        },
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(txt, fn() {
        let t = @ui_dsl.use_theme()
        let sel = selected.get() == opt_val
        {
          font_size: font_sz,
          weight: if sel {
            @ui_protocol.FontWeight::SemiBold
          } else {
            @ui_protocol.FontWeight::Regular
          },
          color: if opt_dis {
            t.text_muted
          } else if sel {
            t.accent_primary
          } else {
            t.text_primary
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let cell = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.h(btn_h),
          @ui_dsl.pad_xy(pad_x, 0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(
            if opt_dis {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
          @ui_dsl.animate(@ui_dsl.motion_color_transition()),
        ]),
        opacity?=if opt_dis { Some((0.5 : Float)) } else { None },
        test_id?=test_id.map(fn(p) { "\{p}-\{opt_val}" }),
        children=[txt],
      )
      @ui_dsl.bind_visual_style(cell, fn() {
        let t = @ui_dsl.use_theme()
        let sel = selected.get() == opt_val
        let is_foc = !opt_dis && focused.get()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(
            if sel {
              widget_color_alpha(t.accent_primary, 0.14)
            } else {
              t.bg_surface
            },
          ),
          border_width: Some((1.0 : Float)),
          border_color: Some(
            if is_foc {
              t.border_focus
            } else if sel {
              t.accent_primary
            } else {
              t.border
            },
          ),
          radius: Some(rad),
          shadow: Some(t.focus_ring_shadow(is_foc)),
        }
      })
      cell
    },
    render_group=fn(btns) {
      @ui_dsl.row(
        gap=4.0,
        align=@ui_protocol.Align::Center,
        test_id?,
        children=btns,
      )
    },
  )
}

///|
/// Naive UI dual-thumb range `slider` (`NSlider range`) with crossover-safe dragging,
/// keyboard arrow/Home/End control, `FocusChange` focus ring, proportional `marks`,
/// `A11yRole::Slider`, and `FormControlContext`.
pub fn range_slider(
  value : @ui_reactive.Signal[(Float, Float)],
  min~ : Float = 0.0,
  max~ : Float = 100.0,
  step~ : Float = 1.0,
  width~ : Float = 240.0,
  show_tooltip~ : Bool = false,
  marks~ : Array[(Float, String)] = [],
  label~ : String = "Range Slider",
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : ((Float, Float)) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let t0 = @ui_dsl.use_theme_peek()
  let track_w = if width < (64.0 : Float) { (64.0 : Float) } else { width }
  let thumb_sz : Float = 16.0
  let half = thumb_sz * (0.5 : Float)
  let travel = track_w - thumb_sz
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let span = if hi - lo > (0.0001 : Float) { hi - lo } else { (1.0 : Float) }
  let ratio_of = fn(v : Float) -> Float { clamp_f32((v - lo) / span, 0.0, 1.0) }
  let rail = @ui_base.headless_range_slider(
    value,
    min~,
    max~,
    step~,
    thumb_size=thumb_sz,
    track_length=track_w,
    label~,
    disabled=eff_disabled,
    on_change~,
    render=fn(rs) {
      let fill_bar = @ui_dsl.row(
        position=@ui_protocol.PositionMode::Absolute,
        top=0.0,
        left=0.0,
        height=@ui_protocol.Size::Px(6.0),
        width=@ui_protocol.Size::Px(0.0),
        bg=t0.accent_primary,
        radius=999.0,
      )
      @ui_dsl.bind_layout_style(fill_bar, fn() {
        let (a, b) = rs.value.get()
        let f1 = rs.ratio_of(a)
        let f2 = rs.ratio_of(b)
        let x1 = half + (if f1 <= f2 { f1 } else { f2 }) * travel
        let x2 = half + (if f2 >= f1 { f2 } else { f1 }) * travel
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(x1),
          width: Some(
            @ui_protocol.Size::Px(if x2 > x1 { x2 - x1 } else { 0.0 }),
          ),
        }
      })
      @ui_dsl.bind_visual_style(fill_bar, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.accent_primary),
          radius: Some(999.0),
        }
      })
      let track = @ui_dsl.row(
        position=@ui_protocol.PositionMode::Relative,
        width=@ui_protocol.Size::Px(track_w),
        height=@ui_protocol.Size::Px(6.0),
        bg=t0.bg_surface_secondary,
        radius=999.0,
        children=[fill_bar],
      )
      @ui_dsl.bind_visual_style(track, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface_secondary),
          radius: Some(999.0),
        }
      })
      let make_thumb = fn(is_high : Bool) -> @ui_dsl.Node {
        let kids : Array[@ui_dsl.Node] = []
        if show_tooltip {
          let tip = @ui_dsl.row(
            position=@ui_protocol.PositionMode::Absolute,
            top=-28.0,
            left=-10.0,
            z_index=600,
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(6.0, 2.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.pointer_events_none(),
              @ui_dsl.bg_dyn(fn() { @ui_protocol.Color::hex(0x1E293BU) }),
              @ui_dsl.opacity_dyn(fn() {
                if rs.hovered.get() || rs.dragging.get() || rs.focused.get() {
                  (1.0 : Float)
                } else {
                  (0.0 : Float)
                }
              }),
            ]),
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let (a, b) = rs.value.get()
                  format_slider_value(if is_high { b } else { a })
                },
                size=11.0,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
            ],
          )
          kids.push(tip)
        }
        let th = @ui_dsl.row(
          position=@ui_protocol.PositionMode::Absolute,
          left=0.0,
          top=4.0,
          width=@ui_protocol.Size::Px(thumb_sz),
          height=@ui_protocol.Size::Px(thumb_sz),
          bg=@ui_protocol.Color::hex(0xFFFFFFU),
          radius=999.0,
          border_width=2.0,
          border_color=t0.accent_primary,
          children=kids,
        )
        @ui_dsl.bind_visual_style(th, fn() {
          let t = @ui_dsl.use_theme()
          let is_foc = !eff_disabled && rs.focused.get()
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(@ui_protocol.Color::hex(0xFFFFFFU)),
            radius: Some(999.0),
            border_width: Some(2.0),
            border_color: Some(
              if is_foc {
                t.border_focus
              } else {
                t.accent_primary
              },
            ),
            shadow: Some(t.focus_ring_shadow(is_foc)),
          }
        })
        @ui_dsl.bind_transform(th, fn() {
          let (a, b) = rs.value.get()
          let f = rs.ratio_of(if is_high { b } else { a })
          @ui_protocol.Transform2D::translate(f * travel, 0.0)
        })
        th
      }
      let th_lo = make_thumb(false)
      let th_hi = make_thumb(true)
      @ui_dsl.row(
        position=@ui_protocol.PositionMode::Relative,
        width=@ui_protocol.Size::Px(track_w),
        height=@ui_protocol.Size::Px(24.0),
        align=@ui_protocol.Align::Center,
        opacity?=if eff_disabled { Some((0.5 : Float)) } else { None },
        test_id?=if marks.is_empty() { test_id } else { None },
        children=[track, th_lo, th_hi],
      )
    },
  )
  if marks.is_empty() {
    return rail
  }
  let mnodes : Array[@ui_dsl.Node] = []
  for m in marks {
    let frac = ratio_of(m.0)
    let left_px = clamp_f32(frac * travel, 0.0, travel)
    let mtxt = @ui_dsl.text(m.1, size=11.0, color=t0.text_muted)
    @ui_dsl.bind_text_style(mtxt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    mnodes.push(
      @ui_dsl.row(
        position=@ui_protocol.PositionMode::Absolute,
        left=left_px,
        top=0.0,
        children=[mtxt],
      ),
    )
  }
  @ui_dsl.column(width=@ui_protocol.Size::Px(track_w), gap=2.0, test_id?, children=[
    rail,
    @ui_dsl.row(
      position=@ui_protocol.PositionMode::Relative,
      width=@ui_protocol.Size::Px(track_w),
      height=@ui_protocol.Size::Px(16.0),
      children=mnodes,
    ),
  ])
}

///|
/// Naive UI `NDatePicker type="daterange"`: paired start & end date selector with
/// optional range `shortcuts`, `is_date_disabled`, reactive theming, and start/end sync.
pub fn date_range_picker(
  range : @ui_reactive.Signal[(String, String)],
  start_placeholder~ : String = "Start date",
  end_placeholder~ : String = "End date",
  separator~ : String = " → ",
  clearable~ : Bool = true,
  disabled~ : Bool = false,
  today? : (Int32, Int32, Int32),
  is_date_disabled? : (Int32, Int32, Int32) -> Bool,
  shortcuts~ : Array[(String, (String, String))] = [],
  test_id? : String,
  on_change~ : ((String, String)) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let base_tid = match test_id {
    Some(p) => p
    None => "date-range-picker"
  }
  let start_sig = @ui_reactive.use_signal(range.peek().0)
  let end_sig = @ui_reactive.use_signal(range.peek().1)
  let _ = @ui_reactive.use_effect(fn() {
    let (s, e) = range.get()
    if start_sig.peek() != s {
      start_sig.set(s)
    }
    if end_sig.peek() != e {
      end_sig.set(e)
    }
  })
  let commit_pair = fn(s : String, e : String) {
    let next = if !s.is_empty() && !e.is_empty() && s > e {
      (e, s)
    } else {
      (s, e)
    }
    range.set(next)
    on_change(next)
  }
  let sep_txt = @ui_dsl.text(
    separator,
    size=13.0,
    color=@ui_dsl.use_theme_peek().text_muted,
  )
  @ui_dsl.bind_text_style(sep_txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let row_children : Array[@ui_dsl.Node] = [
    date_picker(
      start_sig,
      placeholder=start_placeholder,
      clearable~,
      disabled=eff_disabled,
      today?,
      is_date_disabled?,
      width=@ui_protocol.Size::Px(156.0),
      test_id="\{base_tid}-start",
      on_change=fn(s) { commit_pair(s, end_sig.peek()) },
    ),
    sep_txt,
    date_picker(
      end_sig,
      placeholder=end_placeholder,
      clearable~,
      disabled=eff_disabled,
      today?,
      is_date_disabled?,
      width=@ui_protocol.Size::Px(156.0),
      test_id="\{base_tid}-end",
      on_change=fn(e) { commit_pair(start_sig.peek(), e) },
    ),
  ]
  if shortcuts.is_empty() {
    return @ui_dsl.row(
      gap=6.0,
      align=@ui_protocol.Align::Center,
      test_id?,
      children=row_children,
    )
  }
  let sc_btns : Array[@ui_dsl.Node] = []
  for sc in shortcuts {
    let (lbl, pair) = sc
    sc_btns.push(
      button(
        lbl,
        size=@ui_dsl.ControlSize::Tiny,
        variant=ButtonVariant::Ghost,
        disabled=eff_disabled,
        test_id="\{base_tid}-shortcut-\{lbl}",
        on_click=fn() { commit_pair(pair.0, pair.1) },
      ),
    )
  }
  @ui_dsl.column(gap=6.0, test_id?, children=[
    @ui_dsl.row(
      gap=6.0,
      align=@ui_protocol.Align::Center,
      children=row_children,
    ),
    @ui_dsl.row(
      gap=4.0,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      children=sc_btns,
    ),
  ])
}

///|
/// Naive UI `NDatePicker type="datetimerange"`: paired start & end datetime selector.
pub fn datetime_range_picker(
  range : @ui_reactive.Signal[(String, String)],
  start_placeholder~ : String = "Start datetime",
  end_placeholder~ : String = "End datetime",
  separator~ : String = " → ",
  clearable~ : Bool = true,
  disabled~ : Bool = false,
  today? : (Int32, Int32, Int32),
  now_time? : (Int32, Int32, Int32),
  is_date_disabled? : (Int32, Int32, Int32) -> Bool,
  shortcuts~ : Array[(String, (String, String))] = [],
  test_id? : String,
  on_change~ : ((String, String)) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let base_tid = match test_id {
    Some(p) => p
    None => "datetime-range-picker"
  }
  let start_sig = @ui_reactive.use_signal(range.peek().0)
  let end_sig = @ui_reactive.use_signal(range.peek().1)
  let _ = @ui_reactive.use_effect(fn() {
    let (s, e) = range.get()
    if start_sig.peek() != s {
      start_sig.set(s)
    }
    if end_sig.peek() != e {
      end_sig.set(e)
    }
  })
  let commit_pair = fn(s : String, e : String) {
    let next = if !s.is_empty() && !e.is_empty() && s > e {
      (e, s)
    } else {
      (s, e)
    }
    range.set(next)
    on_change(next)
  }
  let sep_txt = @ui_dsl.text(
    separator,
    size=13.0,
    color=@ui_dsl.use_theme_peek().text_muted,
  )
  @ui_dsl.bind_text_style(sep_txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let row_children : Array[@ui_dsl.Node] = [
    datetime_picker(
      start_sig,
      placeholder=start_placeholder,
      clearable~,
      disabled=eff_disabled,
      today?,
      now_time?,
      is_date_disabled?,
      width=@ui_protocol.Size::Px(216.0),
      test_id="\{base_tid}-start",
      on_change=fn(s) { commit_pair(s, end_sig.peek()) },
    ),
    sep_txt,
    datetime_picker(
      end_sig,
      placeholder=end_placeholder,
      clearable~,
      disabled=eff_disabled,
      today?,
      now_time?,
      is_date_disabled?,
      width=@ui_protocol.Size::Px(216.0),
      test_id="\{base_tid}-end",
      on_change=fn(e) { commit_pair(start_sig.peek(), e) },
    ),
  ]
  if shortcuts.is_empty() {
    return @ui_dsl.row(
      gap=6.0,
      align=@ui_protocol.Align::Center,
      test_id?,
      children=row_children,
    )
  }
  let sc_btns : Array[@ui_dsl.Node] = []
  for sc in shortcuts {
    let (lbl, pair) = sc
    sc_btns.push(
      button(
        lbl,
        size=@ui_dsl.ControlSize::Tiny,
        variant=ButtonVariant::Ghost,
        disabled=eff_disabled,
        test_id="\{base_tid}-shortcut-\{lbl}",
        on_click=fn() { commit_pair(pair.0, pair.1) },
      ),
    )
  }
  @ui_dsl.column(gap=6.0, test_id?, children=[
    @ui_dsl.row(
      gap=6.0,
      align=@ui_protocol.Align::Center,
      children=row_children,
    ),
    @ui_dsl.row(
      gap=4.0,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      children=sc_btns,
    ),
  ])
}

///|
/// Naive UI `NDynamicInput`: add, remove, and reorder repeatable form rows
/// with **stable per-row IDs** (safe across insert/remove/swap!) respecting `min`/`max`.
pub fn[T : Eq] dynamic_input(
  items : @ui_reactive.Signal[Array[T]],
  create_default : () -> T,
  render_row : (T, Int32, (T) -> Unit) -> @ui_dsl.Node,
  min~ : Int32 = 0,
  max? : Int32,
  add_label~ : String = "+ Add Item",
  show_sort_button~ : Bool = false,
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (Array[T]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let base_tid = match test_id {
    Some(p) => p
    None => "dynamic-input"
  }
  let next_row_id : Ref[Int32] = Ref(1)
  let alloc_row_id = fn() -> Int32 {
    let id = next_row_id.val
    next_row_id.val = id + 1
    id
  }
  let row_ids : Ref[Array[Int32]] = Ref([])
  let init_len = items.peek().length()
  for _ in 0..<init_len {
    row_ids.val.push(alloc_row_id())
  }
  let sync_ids_len = fn(target_len : Int32) {
    while row_ids.val.length() < target_len {
      row_ids.val.push(alloc_row_id())
    }
    while row_ids.val.length() > target_len {
      let _ = row_ids.val.pop()
    }
  }
  let index_of_row_id = fn(rid : Int32) -> Int32 {
    for i in 0..<row_ids.val.length() {
      if row_ids.val[i] == rid {
        return i
      }
    }
    -1
  }
  let can_add = fn(len : Int32) -> Bool {
    if eff_disabled {
      return false
    }
    match max {
      Some(lim) => len < lim
      None => true
    }
  }
  let can_remove = fn(len : Int32) -> Bool { !eff_disabled && len > min }
  let insert_after_id = fn(rid : Int32) {
    let cur = items.peek()
    if !can_add(cur.length()) {
      return
    }
    sync_ids_len(cur.length())
    let idx = index_of_row_id(rid)
    let next : Array[T] = []
    let next_ids : Array[Int32] = []
    if idx < 0 || idx >= cur.length() {
      for i in 0..<cur.length() {
        next.push(cur[i])
        next_ids.push(row_ids.val[i])
      }
      next.push(create_default())
      next_ids.push(alloc_row_id())
    } else {
      for i in 0..<cur.length() {
        next.push(cur[i])
        next_ids.push(row_ids.val[i])
        if i == idx {
          next.push(create_default())
          next_ids.push(alloc_row_id())
        }
      }
    }
    row_ids.val = next_ids
    items.set(next)
    on_change(next)
  }
  let remove_by_id = fn(rid : Int32) {
    let cur = items.peek()
    if !can_remove(cur.length()) {
      return
    }
    sync_ids_len(cur.length())
    let idx = index_of_row_id(rid)
    if idx < 0 || idx >= cur.length() {
      return
    }
    let next : Array[T] = []
    let next_ids : Array[Int32] = []
    for i in 0..<cur.length() {
      if i != idx {
        next.push(cur[i])
        next_ids.push(row_ids.val[i])
      }
    }
    row_ids.val = next_ids
    items.set(next)
    on_change(next)
  }
  let move_by_id = fn(rid : Int32, delta : Int32) {
    let cur = items.peek()
    sync_ids_len(cur.length())
    let a = index_of_row_id(rid)
    let b = a + delta
    if a < 0 || b < 0 || a >= cur.length() || b >= cur.length() {
      return
    }
    let next = cur.copy()
    let tmp = next[a]
    next[a] = next[b]
    next[b] = tmp
    let next_ids = row_ids.val.copy()
    let tmp_id = next_ids[a]
    next_ids[a] = next_ids[b]
    next_ids[b] = tmp_id
    row_ids.val = next_ids
    items.set(next)
    on_change(next)
  }
  let update_by_id = fn(rid : Int32, val : T) {
    let cur = items.peek()
    sync_ids_len(cur.length())
    let idx = index_of_row_id(rid)
    if idx < 0 || idx >= cur.length() {
      return
    }
    let next = cur.copy()
    next[idx] = val
    items.set(next)
    on_change(next)
  }
  let rows_node = @ui_dsl.for_each(
    fn() {
      let arr = items.get()
      sync_ids_len(arr.length())
      let keyed : Array[(Int32, Int32, T)] = Array(capacity=arr.length())
      for i in 0..<arr.length() {
        keyed.push((row_ids.val[i], i, arr[i]))
      }
      keyed
    },
    key=fn(entry) { entry.0 },
    fn(entry) {
      let (rid, init_idx, val) = entry
      let row_body = render_row(val, init_idx, fn(updated) {
        update_by_id(rid, updated)
      })
      let ctrl_btns : Array[@ui_dsl.Node] = [
        button(
          "−",
          size=@ui_dsl.ControlSize::Small,
          variant=ButtonVariant::Secondary,
          circle=true,
          disabled_when=fn() { !can_remove(items.get().length()) },
          test_id="\{base_tid}-remove-\{init_idx}",
          on_click=fn() { remove_by_id(rid) },
        ),
        button(
          "+",
          size=@ui_dsl.ControlSize::Small,
          variant=ButtonVariant::Secondary,
          circle=true,
          disabled_when=fn() { !can_add(items.get().length()) },
          test_id="\{base_tid}-add-\{init_idx}",
          on_click=fn() { insert_after_id(rid) },
        ),
      ]
      if show_sort_button {
        ctrl_btns.push(
          button(
            "↑",
            size=@ui_dsl.ControlSize::Small,
            variant=ButtonVariant::Ghost,
            disabled_when=fn() {
              let _ = items.get()
              eff_disabled || index_of_row_id(rid) <= 0
            },
            test_id="\{base_tid}-up-\{init_idx}",
            on_click=fn() { move_by_id(rid, -1) },
          ),
        )
        ctrl_btns.push(
          button(
            "↓",
            size=@ui_dsl.ControlSize::Small,
            variant=ButtonVariant::Ghost,
            disabled_when=fn() {
              let len = items.get().length()
              eff_disabled || index_of_row_id(rid) >= len - 1
            },
            test_id="\{base_tid}-down-\{init_idx}",
            on_click=fn() { move_by_id(rid, 1) },
          ),
        )
      }
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        align=@ui_protocol.Align::Center,
        test_id="\{base_tid}-row-\{init_idx}",
        children=[
          @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
            row_body,
          ]),
          @ui_dsl.row(
            gap=4.0,
            align=@ui_protocol.Align::Center,
            children=ctrl_btns,
          ),
        ],
      )
    },
    gap=8.0,
  )
  let empty_add = @ui_dsl.show(fn() { items.get().is_empty() }, fn() {
    button(
      add_label,
      variant=ButtonVariant::Secondary,
      dashed=true,
      block=true,
      disabled=eff_disabled,
      test_id="\{base_tid}-add-empty",
      on_click=fn() { insert_after_id(-1) },
    )
  })
  @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, test_id?, children=[
    rows_node, empty_add,
  ])
}

///|
/// Naive UI `NDynamicTags`: inline `tag` chip list with an in-place `+` trigger button
/// that expands into a focused inline `text_input` (`Enter`/blur commits, `Esc` cancels
/// via non-clobbering wrapper `KeyDown` handler).
pub fn dynamic_tags(
  tags : @ui_reactive.Signal[Array[String]],
  max? : Int32,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Small,
  variant~ : TagVariant = TagVariant::Default,
  round~ : Bool = false,
  closable~ : Bool = true,
  add_label~ : String = "+ New Tag",
  placeholder~ : String = "Tag...",
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let base_tid = match test_id {
    Some(p) => p
    None => "dynamic-tags"
  }
  let adding = @ui_reactive.use_signal(false)
  let draft = @ui_reactive.use_signal("")
  let can_add = fn() -> Bool {
    if eff_disabled {
      return false
    }
    match max {
      Some(lim) => tags.get().length() < lim
      None => true
    }
  }
  let commit_draft = fn() {
    let raw = draft.peek().trim().to_owned()
    if !raw.is_empty() {
      let cur = tags.peek()
      if !cur.contains(raw) {
        let next = cur.copy()
        next.push(raw)
        tags.set(next)
        on_change(next)
      }
    }
    draft.set("")
    adding.set(false)
  }
  let remove_tag = fn(val : String) {
    let next : Array[String] = []
    for t in tags.peek() {
      if t != val {
        next.push(t)
      }
    }
    tags.set(next)
    on_change(next)
  }
  let chips = @ui_dsl.for_each(
    fn() { tags.get() },
    key=fn(t) { t },
    fn(val) {
      tag(
        val,
        variant~,
        size~,
        round~,
        closable=closable && !eff_disabled,
        disabled=eff_disabled,
        test_id="\{base_tid}-tag-\{val}",
        on_close=fn() { remove_tag(val) },
      )
    },
    direction=@ui_protocol.Direction::Row,
    gap=6.0,
  )
  let add_trigger = @ui_dsl.show(fn() { !adding.get() && can_add() }, fn() {
    button(
      add_label,
      size=@ui_dsl.ControlSize::Tiny,
      variant=ButtonVariant::Secondary,
      dashed=true,
      test_id="\{base_tid}-add-btn",
      on_click=fn() {
        draft.set("")
        adding.set(true)
      },
    )
  })
  let inline_editor = @ui_dsl.show(fn() { adding.get() }, fn() {
    let inp = text_input(
      draft,
      placeholder~,
      size=InputSize::Tiny,
      width=@ui_protocol.Size::Px(110.0),
      test_id="\{base_tid}-input",
      on_blur=fn() { commit_draft() },
      on_submit=fn(_) { commit_draft() },
    )
    @ui_dsl.on_mounted(fn() { @ui_protocol.request_focus(inp.id()) })
    // Bind Escape on a wrapper row so text_input's own KeyDown handler is NEVER overwritten!
    let wrap = @ui_dsl.row(children=[inp])
    let esc_hid = @ui_protocol.register_handler(fn(evt) {
      if evt
        is @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) &&
        key_code == @ui_protocol.KEY_ESCAPE {
        draft.set("")
        adding.set(false)
      }
    })
    @ui_protocol.emit_bind_event(
      wrap.id(),
      @ui_protocol.EventKind::KeyDown,
      esc_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(esc_hid) })
    wrap
  })
  @ui_dsl.row(
    gap=6.0,
    flex_wrap=@ui_protocol.FlexWrap::Wrap,
    align=@ui_protocol.Align::Center,
    test_id?,
    children=[chips, add_trigger, inline_editor],
  )
}
