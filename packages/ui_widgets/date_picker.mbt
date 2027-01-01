///|
/// Naive UI-inspired DatePicker / TimePicker / DateTimePicker built in 100% pure MoonBit
/// (dual-target `--target all`) with Sakamoto calendar grid, 3-column scrollable time picker,
/// viewport-clamped floating popup cards, click-outside dismissal, and 120Hz transitions.

///|
#derive(Eq, Debug)
pub(all) enum DatePickerMode {
  Date
  Time
  DateTime
}

///|
fn dp_resolve_now(
  today : (Int32, Int32, Int32)?,
  now_time : (Int32, Int32, Int32)?,
) -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  let (cy, cm, cd, ch, cmi, cs) = @ui_protocol.current_local_datetime()
  let (y, m, d) = match today {
    Some(v) => v
    None => (cy, cm, cd)
  }
  let (h, mi, s) = match now_time {
    Some(v) => v
    None => (ch, cmi, cs)
  }
  (y, m, d, h, mi, s)
}

///|
#derive(Eq)
priv struct CalendarCell {
  year : Int32
  month : Int32
  day : Int32
  in_month : Bool
}

///|
fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 30
  }
}

///|
/// Sakamoto algorithm returning `0 = Sunday .. 6 = Saturday`.
fn day_of_week_sun0(year : Int32, month : Int32, day : Int32) -> Int32 {
  let offsets : Array[Int32] = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
  let y = if month < 3 { year - 1 } else { year }
  let m_idx = if month >= 1 && month <= 12 { month - 1 } else { 0 }
  let raw = (y + y / 4 - y / 100 + y / 400 + offsets[m_idx] + day) % 7
  if raw < 0 {
    raw + 7
  } else {
    raw
  }
}

///|
/// Monday-first weekday index (`0 = Monday .. 6 = Sunday`).
fn day_of_week_mon0(year : Int32, month : Int32, day : Int32) -> Int32 {
  (day_of_week_sun0(year, month, day) + 6) % 7
}

///|
fn build_calendar_grid(
  view_year : Int32,
  view_month : Int32,
) -> Array[CalendarCell] {
  let cells : Array[CalendarCell] = []
  let first_dow = day_of_week_mon0(view_year, view_month, 1)
  let (prev_y, prev_m) = if view_month == 1 {
    (view_year - 1, 12)
  } else {
    (view_year, view_month - 1)
  }
  let prev_dim = days_in_month(prev_y, prev_m)
  for i in 0..<first_dow {
    cells.push({
      year: prev_y,
      month: prev_m,
      day: prev_dim - first_dow + 1 + i,
      in_month: false,
    })
  }
  let dim = days_in_month(view_year, view_month)
  for d in 1..<=dim {
    cells.push({ year: view_year, month: view_month, day: d, in_month: true, })
  }
  let (next_y, next_m) = if view_month == 12 {
    (view_year + 1, 1)
  } else {
    (view_year, view_month + 1)
  }
  let mut nd = 1
  while cells.length() < 42 {
    cells.push({ year: next_y, month: next_m, day: nd, in_month: false, })
    nd += 1
  }
  cells
}

///|
fn dp_pad2(n : Int32) -> String {
  if n < 10 && n >= 0 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn dp_pad4(n : Int32) -> String {
  if n < 10 {
    "000\{n}"
  } else if n < 100 {
    "00\{n}"
  } else if n < 1000 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn format_date_iso(year : Int32, month : Int32, day : Int32) -> String {
  "\{dp_pad4(year)}-\{dp_pad2(month)}-\{dp_pad2(day)}"
}

///|
fn format_time_iso(hour : Int32, minute : Int32, sec : Int32) -> String {
  "\{dp_pad2(hour)}:\{dp_pad2(minute)}:\{dp_pad2(sec)}"
}

///|
fn format_datetime_iso(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
  sec : Int32,
) -> String {
  "\{format_date_iso(year, month, day)} \{format_time_iso(hour, minute, sec)}"
}

///|
fn parse_digits_slice(
  chars : Array[Char],
  start : Int32,
  len : Int32,
) -> Int32? {
  if start < 0 || start + len > chars.length() {
    return None
  }
  let mut acc = 0
  for i in 0..<len {
    let c = chars[start + i]
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn parse_date_iso(raw : String) -> (Int32, Int32, Int32)? {
  let trimmed = raw.trim().to_owned()
  let chars = trimmed.to_array()
  if chars.length() < 10 || chars[4] != '-' || chars[7] != '-' {
    return None
  }
  match
    (
      parse_digits_slice(chars, 0, 4),
      parse_digits_slice(chars, 5, 2),
      parse_digits_slice(chars, 8, 2),
    ) {
    (Some(y), Some(m), Some(d)) =>
      if y >= 1 && m >= 1 && m <= 12 && d >= 1 && d <= days_in_month(y, m) {
        Some((y, m, d))
      } else {
        None
      }
    _ => None
  }
}

///|
fn parse_time_iso(raw : String) -> (Int32, Int32, Int32)? {
  let trimmed = raw.trim().to_owned()
  let chars = trimmed.to_array()
  if chars.length() >= 8 && chars[2] == ':' && chars[5] == ':' {
    match
      (
        parse_digits_slice(chars, 0, 2),
        parse_digits_slice(chars, 3, 2),
        parse_digits_slice(chars, 6, 2),
      ) {
      (Some(h), Some(mi), Some(s)) =>
        if h >= 0 && h <= 23 && mi >= 0 && mi <= 59 && s >= 0 && s <= 59 {
          Some((h, mi, s))
        } else {
          None
        }
      _ => None
    }
  } else if chars.length() >= 5 && chars[2] == ':' {
    match (parse_digits_slice(chars, 0, 2), parse_digits_slice(chars, 3, 2)) {
      (Some(h), Some(mi)) =>
        if h >= 0 && h <= 23 && mi >= 0 && mi <= 59 {
          Some((h, mi, 0))
        } else {
          None
        }
      _ => None
    }
  } else {
    None
  }
}

///|
fn parse_datetime_iso(
  raw : String,
) -> (Int32, Int32, Int32, Int32, Int32, Int32)? {
  let trimmed = raw.trim().to_owned()
  if trimmed.length() < 16 {
    return None
  }
  let date_part = trimmed[0:10].to_owned()
  let rest = trimmed[11:trimmed.length()].to_owned()
  match (parse_date_iso(date_part), parse_time_iso(rest)) {
    (Some((y, m, d)), Some((h, mi, s))) => Some((y, m, d, h, mi, s))
    _ => None
  }
}

///|
fn dp_focus_shadow(
  c : @ui_protocol.Color,
  active : Bool,
) -> @ui_protocol.BoxShadow {
  @ui_dsl.use_theme_peek().focus_ring_shadow(active, color=c)
}

///|
fn dp_suffix_icon(mode : DatePickerMode) -> @ui_dsl.Node {
  match mode {
    Time =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(14.0),
          @ui_dsl.h(14.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.border_dyn(fn() {
            ((1.4 : Float), @ui_dsl.use_theme().text_muted)
          }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(4.0),
              @ui_dsl.h(4.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().text_muted }),
            ]),
          ),
        ],
      )
    Date | DateTime =>
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(14.0),
          @ui_dsl.h(14.0),
          @ui_dsl.radius(3.0),
          @ui_dsl.clip_overflow(),
          @ui_dsl.border_dyn(fn() {
            ((1.3 : Float), @ui_dsl.use_theme().text_muted)
          }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.h(4.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().text_muted }),
            ]),
          ),
        ],
      )
  }
}

///|
fn dp_nav_button(
  glyph : String,
  label : String,
  tid : String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let txt = @ui_dsl.text(
    glyph,
    size=13.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_secondary,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: if hovered.get() {
        t.accent_primary
      } else {
        t.text_secondary
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(26.0),
      @ui_dsl.h(26.0),
      @ui_dsl.radius(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() {
        if hovered.get() {
          @ui_dsl.use_theme().bg_surface_secondary
        } else {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id=tid,
    children=[txt],
  )
  let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
  let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerEnter,
    enter_hid,
  )
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerLeave,
    leave_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(enter_hid)
    @ui_protocol.unregister_handler(leave_hid)
  })
  @ui_base.headless_button(btn, label, on_press~)
}

///|
fn dp_footer_button(
  label : String,
  primary~ : Bool = false,
  tid : String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let txt = @ui_dsl.text(
    label,
    size=12.0,
    weight=if primary {
      @ui_protocol.FontWeight::SemiBold
    } else {
      @ui_protocol.FontWeight::Medium
    },
    color=if primary { t0.text_on_accent } else { t0.text_primary },
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: if primary {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      },
      color: if primary {
        t.text_on_accent
      } else if hovered.get() {
        t.accent_primary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(26.0),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.radius(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if primary {
          if hovered.get() {
            t.accent_hover
          } else {
            t.accent_primary
          }
        } else if hovered.get() {
          t.bg_surface_secondary
        } else {
          t.bg_surface
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if primary {
          ((1.0 : Float), t.accent_primary)
        } else if hovered.get() {
          ((1.0 : Float), t.accent_hover)
        } else {
          ((1.0 : Float), t.border_subtle)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id=tid,
    children=[txt],
  )
  let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
  let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
  @ui_protocol.emit_bind_event(
    box.id(),
    @ui_protocol.EventKind::PointerEnter,
    enter_hid,
  )
  @ui_protocol.emit_bind_event(
    box.id(),
    @ui_protocol.EventKind::PointerLeave,
    leave_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(enter_hid)
    @ui_protocol.unregister_handler(leave_hid)
  })
  @ui_base.headless_button(box, label, on_press~)
}

///|
fn dp_footer_button_dyn(
  label_fn : () -> String,
  a11y_label : String,
  primary~ : Bool = false,
  tid : String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let txt = @ui_dsl.text_dyn(
    label_fn,
    size=12.0,
    weight=if primary {
      @ui_protocol.FontWeight::SemiBold
    } else {
      @ui_protocol.FontWeight::Medium
    },
    color=if primary { t0.text_on_accent } else { t0.text_primary },
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: if primary {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      },
      color: if primary {
        t.text_on_accent
      } else if hovered.get() {
        t.accent_primary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(26.0),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.radius(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if primary {
          if hovered.get() {
            t.accent_hover
          } else {
            t.accent_primary
          }
        } else if hovered.get() {
          t.bg_surface_secondary
        } else {
          t.bg_surface
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if primary {
          ((1.0 : Float), t.accent_primary)
        } else if hovered.get() {
          ((1.0 : Float), t.accent_hover)
        } else {
          ((1.0 : Float), t.border_subtle)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id=tid,
    children=[txt],
  )
  let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
  let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
  @ui_protocol.emit_bind_event(
    box.id(),
    @ui_protocol.EventKind::PointerEnter,
    enter_hid,
  )
  @ui_protocol.emit_bind_event(
    box.id(),
    @ui_protocol.EventKind::PointerLeave,
    leave_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(enter_hid)
    @ui_protocol.unregister_handler(leave_hid)
  })
  @ui_base.headless_button(box, a11y_label, on_press~)
}

///|
fn dp_calendar_panel(
  base_tid : String,
  view_year : @ui_reactive.Signal[Int32],
  view_month : @ui_reactive.Signal[Int32],
  draft_year : @ui_reactive.Signal[Int32],
  draft_month : @ui_reactive.Signal[Int32],
  draft_day : @ui_reactive.Signal[Int32],
  draft_has_date : @ui_reactive.Signal[Bool],
  today_ymd : (Int32, Int32, Int32),
  is_date_disabled : ((Int32, Int32, Int32) -> Bool)?,
  on_pick_day : (Int32, Int32, Int32) -> Unit,
) -> @ui_dsl.Node {
  // 0 = Day grid, 1 = Month selector (1..12), 2 = Year decade selector (12 years)
  let cal_view = @ui_reactive.use_signal(0)
  let grid_cells = @ui_reactive.use_memo(fn() {
    build_calendar_grid(view_year.get(), view_month.get())
  })
  let t0 = @ui_dsl.use_theme_peek()
  let month_label_hov = @ui_reactive.use_signal(false)
  let month_label = @ui_dsl.text_dyn(
    fn() {
      let y = view_year.get()
      match cal_view.get() {
        1 => "\{y} 年"
        2 => {
          let base_y = y / 10 * 10
          "\{base_y} - \{base_y + 9}"
        }
        _ => "\{y} 年 \{dp_pad2(view_month.get())} 月"
      }
    },
    size=13.5,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=t0.text_primary,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
    test_id="\{base_tid}-month-label",
  )
  @ui_dsl.bind_text_style(month_label, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.5,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: if month_label_hov.get() {
        t.accent_primary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let month_label_btn_raw = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(6.0, 2.0),
      @ui_dsl.radius(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() {
        if month_label_hov.get() {
          @ui_dsl.use_theme().bg_surface_secondary
        } else {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        }
      }),
    ]),
    children=[month_label],
  )
  let ml_enter = @ui_protocol.register_handler(fn(_) {
    month_label_hov.set(true)
  })
  let ml_leave = @ui_protocol.register_handler(fn(_) {
    month_label_hov.set(false)
  })
  @ui_protocol.emit_bind_event(
    month_label_btn_raw.id(),
    @ui_protocol.EventKind::PointerEnter,
    ml_enter,
  )
  @ui_protocol.emit_bind_event(
    month_label_btn_raw.id(),
    @ui_protocol.EventKind::PointerLeave,
    ml_leave,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(ml_enter)
    @ui_protocol.unregister_handler(ml_leave)
  })
  let month_label_btn = @ui_base.headless_button(
    month_label_btn_raw,
    "Switch calendar view",
    on_press=fn() {
      let next_v = (cal_view.peek() + 1) % 3
      cal_view.set(next_v)
    },
  )
  let header = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.pad_edge(@ui_protocol.Edge::only(bottom=6.0)),
    ]),
    children=[
      @ui_dsl.row(gap=2.0, align=@ui_protocol.Align::Center, children=[
        dp_nav_button("«", "Previous Year", "\{base_tid}-prev-year", fn() {
          let step = if cal_view.peek() == 2 { 10 } else { 1 }
          let y = view_year.peek()
          if y - step >= 1900 {
            view_year.set(y - step)
          }
        }),
        dp_nav_button("‹", "Previous Month", "\{base_tid}-prev-month", fn() {
          if cal_view.peek() == 2 {
            let y = view_year.peek()
            if y - 10 >= 1900 {
              view_year.set(y - 10)
            }
          } else if cal_view.peek() == 1 {
            let y = view_year.peek()
            if y > 1900 {
              view_year.set(y - 1)
            }
          } else {
            let y = view_year.peek()
            let m = view_month.peek()
            if m == 1 {
              if y > 1900 {
                view_year.set(y - 1)
                view_month.set(12)
              }
            } else {
              view_month.set(m - 1)
            }
          }
        }),
      ]),
      month_label_btn,
      @ui_dsl.row(gap=2.0, align=@ui_protocol.Align::Center, children=[
        dp_nav_button("›", "Next Month", "\{base_tid}-next-month", fn() {
          if cal_view.peek() == 2 {
            view_year.set(view_year.peek() + 10)
          } else if cal_view.peek() == 1 {
            view_year.set(view_year.peek() + 1)
          } else {
            let y = view_year.peek()
            let m = view_month.peek()
            if m == 12 {
              view_year.set(y + 1)
              view_month.set(1)
            } else {
              view_month.set(m + 1)
            }
          }
        }),
        dp_nav_button("»", "Next Year", "\{base_tid}-next-year", fn() {
          let step = if cal_view.peek() == 2 { 10 } else { 1 }
          view_year.set(view_year.peek() + step)
        }),
      ]),
    ],
  )
  let seven_cols : Array[@ui_protocol.GridTrack] = [
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
  ]
  let weekday_names : Array[String] = [
    "一", "二", "三", "四", "五", "六", "日",
  ]
  let weekday_nodes : Array[@ui_dsl.Node] = []
  for wd in weekday_names {
    let wn = @ui_dsl.text(
      wd,
      size=12.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_muted,
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(wn, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    weekday_nodes.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.h(24.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
        ]),
        children=[wn],
      ),
    )
  }
  let weekdays_grid = @ui_dsl.grid(
    columns=seven_cols,
    gap=2.0,
    width=@ui_protocol.Size::Fill,
    children=weekday_nodes,
  )
  let day_nodes : Array[@ui_dsl.Node] = []
  for idx in 0..<42 {
    let slot = idx
    let hovered = @ui_reactive.use_signal(false)
    let is_selected = fn() -> Bool {
      let c = grid_cells.get()[slot]
      draft_has_date.get() &&
      c.year == draft_year.get() &&
      c.month == draft_month.get() &&
      c.day == draft_day.get()
    }
    let is_today = fn() -> Bool {
      let c = grid_cells.get()[slot]
      c.year == today_ymd.0 && c.month == today_ymd.1 && c.day == today_ymd.2
    }
    let is_cell_disabled = fn() -> Bool {
      match is_date_disabled {
        Some(pred) => {
          let c = grid_cells.get()[slot]
          pred(c.year, c.month, c.day)
        }
        None => false
      }
    }
    let is_cell_disabled_peek = fn() -> Bool {
      match is_date_disabled {
        Some(pred) => {
          let c = grid_cells.peek()[slot]
          pred(c.year, c.month, c.day)
        }
        None => false
      }
    }
    let day_txt = @ui_dsl.text_dyn(
      fn() { "\{grid_cells.get()[slot].day}" },
      size=12.5,
      weight=@ui_protocol.FontWeight::Regular,
      color=t0.text_primary,
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(day_txt, fn() {
      let t = @ui_dsl.use_theme()
      let c = grid_cells.get()[slot]
      let dis = is_cell_disabled()
      let sel = !dis && is_selected()
      let td = is_today()
      {
        font_size: 12.5,
        weight: if sel || td {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if dis {
          t.text_muted
        } else if sel {
          t.text_on_accent
        } else if td {
          t.accent_primary
        } else if !c.in_month {
          t.text_muted
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let cell_node = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.h(30.0),
        @ui_dsl.radius(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.visual_dyn(fn() {
          let t = @ui_dsl.use_theme()
          let dis = is_cell_disabled()
          let sel = !dis && is_selected()
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(
              if dis {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              } else if sel {
                t.accent_primary
              } else if hovered.get() {
                t.bg_surface_secondary
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              },
            ),
            border_width: Some((1.0 : Float)),
            border_color: Some(
              if !dis && is_today() && !sel {
                t.accent_primary
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              },
            ),
            opacity: Some(if dis { (0.38 : Float) } else { (1.0 : Float) }),
            cursor: Some(
              if dis {
                @ui_protocol.CursorIcon::NotAllowed
              } else {
                @ui_protocol.CursorIcon::Pointer
              },
            ),
            radius: Some((6.0 : Float)),
          }
        }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id="\{base_tid}-day-\{slot}",
      children=[day_txt],
    )
    let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
    let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
    let click_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) => {
          if is_cell_disabled_peek() {
            return
          }
          let c = grid_cells.peek()[slot]
          if !c.in_month {
            view_year.set(c.year)
            view_month.set(c.month)
          }
          on_pick_day(c.year, c.month, c.day)
        }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      cell_node.id(),
      @ui_protocol.EventKind::PointerEnter,
      enter_hid,
    )
    @ui_protocol.emit_bind_event(
      cell_node.id(),
      @ui_protocol.EventKind::PointerLeave,
      leave_hid,
    )
    @ui_protocol.emit_bind_event(
      cell_node.id(),
      @ui_protocol.EventKind::Click,
      click_hid,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(enter_hid)
      @ui_protocol.unregister_handler(leave_hid)
      @ui_protocol.unregister_handler(click_hid)
    })
    day_nodes.push(cell_node)
  }
  let days_grid = @ui_dsl.grid(
    columns=seven_cols,
    gap=2.0,
    row_gap=2.0,
    width=@ui_protocol.Size::Fill,
    children=day_nodes,
  )
  let three_cols : Array[@ui_protocol.GridTrack] = [
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
    @ui_protocol.GridTrack::Fr(1.0),
  ]
  let body_node = @ui_dsl.show(
    fn() { cal_view.get() == 0 },
    fallback=fn() {
      @ui_dsl.show(
        fn() { cal_view.get() == 1 },
        fallback=fn() {
          // Decade year picker (base-1 .. base+10)
          let y_cells : Array[@ui_dsl.Node] = []
          for idx in 0..<12 {
            let offset = idx - 1
            let hov = @ui_reactive.use_signal(false)
            let cell_y = fn() -> Int32 { view_year.get() / 10 * 10 + offset }
            let is_cur = fn() -> Bool { cell_y() == view_year.get() }
            let y_txt = @ui_dsl.text_dyn(
              fn() { "\{cell_y()}" },
              size=12.5,
              color=t0.text_primary,
              align=@ui_protocol.TextAlign::Center,
            )
            @ui_dsl.bind_text_style(y_txt, fn() {
              let t = @ui_dsl.use_theme()
              let sel = is_cur()
              {
                font_size: 12.5,
                weight: if sel {
                  @ui_protocol.FontWeight::SemiBold
                } else {
                  @ui_protocol.FontWeight::Regular
                },
                color: if sel {
                  t.text_on_accent
                } else if offset < 0 || offset > 9 {
                  t.text_muted
                } else {
                  t.text_primary
                },
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            let y_btn = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.h(36.0),
                @ui_dsl.radius(6.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if is_cur() {
                    t.accent_primary
                  } else if hov.get() {
                    t.bg_surface_secondary
                  } else {
                    @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                  }
                }),
              ]),
              test_id="\{base_tid}-year-cell-\{idx}",
              children=[y_txt],
            )
            let eh = @ui_protocol.register_handler(fn(_) { hov.set(true) })
            let lh = @ui_protocol.register_handler(fn(_) { hov.set(false) })
            @ui_protocol.emit_bind_event(
              y_btn.id(),
              @ui_protocol.EventKind::PointerEnter,
              eh,
            )
            @ui_protocol.emit_bind_event(
              y_btn.id(),
              @ui_protocol.EventKind::PointerLeave,
              lh,
            )
            @ui_reactive.on_cleanup(fn() {
              @ui_protocol.unregister_handler(eh)
              @ui_protocol.unregister_handler(lh)
            })
            y_cells.push(
              @ui_base.headless_button(y_btn, "Select year", on_press=fn() {
                let picked = view_year.peek() / 10 * 10 + offset
                view_year.set(picked)
                cal_view.set(1)
              }),
            )
          }
          @ui_dsl.grid(
            columns=three_cols,
            gap=4.0,
            row_gap=4.0,
            width=@ui_protocol.Size::Fill,
            children=y_cells,
          )
        },
        fn() {
          // 12-month grid
          let m_cells : Array[@ui_dsl.Node] = []
          for m in 1..<=12 {
            let mv = m
            let hov = @ui_reactive.use_signal(false)
            let is_cur = fn() -> Bool { view_month.get() == mv }
            let m_txt = @ui_dsl.text(
              "\{mv} 月",
              size=12.5,
              color=t0.text_primary,
              align=@ui_protocol.TextAlign::Center,
            )
            @ui_dsl.bind_text_style(m_txt, fn() {
              let t = @ui_dsl.use_theme()
              let sel = is_cur()
              {
                font_size: 12.5,
                weight: if sel {
                  @ui_protocol.FontWeight::SemiBold
                } else {
                  @ui_protocol.FontWeight::Regular
                },
                color: if sel {
                  t.text_on_accent
                } else {
                  t.text_primary
                },
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            let m_btn = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.h(36.0),
                @ui_dsl.radius(6.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if is_cur() {
                    t.accent_primary
                  } else if hov.get() {
                    t.bg_surface_secondary
                  } else {
                    @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                  }
                }),
              ]),
              test_id="\{base_tid}-month-cell-\{mv}",
              children=[m_txt],
            )
            let eh = @ui_protocol.register_handler(fn(_) { hov.set(true) })
            let lh = @ui_protocol.register_handler(fn(_) { hov.set(false) })
            @ui_protocol.emit_bind_event(
              m_btn.id(),
              @ui_protocol.EventKind::PointerEnter,
              eh,
            )
            @ui_protocol.emit_bind_event(
              m_btn.id(),
              @ui_protocol.EventKind::PointerLeave,
              lh,
            )
            @ui_reactive.on_cleanup(fn() {
              @ui_protocol.unregister_handler(eh)
              @ui_protocol.unregister_handler(lh)
            })
            m_cells.push(
              @ui_base.headless_button(m_btn, "\{mv} 月", on_press=fn() {
                view_month.set(mv)
                cal_view.set(0)
              }),
            )
          }
          @ui_dsl.grid(
            columns=three_cols,
            gap=4.0,
            row_gap=4.0,
            width=@ui_protocol.Size::Fill,
            children=m_cells,
          )
        },
      )
    },
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
        weekdays_grid, days_grid,
      ])
    },
  )
  @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(4.0)]),
    children=[header, body_node],
  )
}

///|
fn dp_time_column(
  title : String,
  count : Int32,
  selected : @ui_reactive.Signal[Int32],
  tid_prefix : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let hdr_txt = @ui_dsl.text(
    title,
    size=11.5,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(hdr_txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 11.5,
      weight: @ui_protocol.FontWeight::Medium,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let rows : Array[@ui_dsl.Node] = []
  for i in 0..<count {
    let val = i
    let hovered = @ui_reactive.use_signal(false)
    let is_sel = fn() { selected.get() == val }
    let lbl = @ui_dsl.text(
      dp_pad2(val),
      size=12.5,
      weight=@ui_protocol.FontWeight::Regular,
      color=t0.text_primary,
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      let sel = is_sel()
      {
        font_size: 12.5,
        weight: if sel {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if sel {
          t.accent_primary
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let row_node = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(28.0),
        @ui_dsl.radius(5.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_sel() {
            color_with_alpha(t.accent_primary, b'\x24')
          } else if hovered.get() {
            t.bg_surface_secondary
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          }
        }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id="\{tid_prefix}-\{val}",
      children=[lbl],
    )
    let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
    let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
    let click_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          selected.set(val)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      row_node.id(),
      @ui_protocol.EventKind::PointerEnter,
      enter_hid,
    )
    @ui_protocol.emit_bind_event(
      row_node.id(),
      @ui_protocol.EventKind::PointerLeave,
      leave_hid,
    )
    @ui_protocol.emit_bind_event(
      row_node.id(),
      @ui_protocol.EventKind::Click,
      click_hid,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(enter_hid)
      @ui_protocol.unregister_handler(leave_hid)
      @ui_protocol.unregister_handler(click_hid)
    })
    rows.push(row_node)
  }
  let scroller = @ui_dsl.scroll_container(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(192.0),
    style=@ui_dsl.Style::of([@ui_dsl.gap(2.0), @ui_dsl.pad_xy(3.0, 2.0)]),
    children=rows,
  )
  @ui_dsl.on_mounted(fn() {
    let idx = selected.peek()
    if idx > 0 {
      let target_y = Float::from_int(idx) * (30.0 : Float) - (60.0 : Float)
      let clamped_y = if target_y < (0.0 : Float) {
        (0.0 : Float)
      } else {
        target_y
      }
      @ui_protocol.scroll_to(
        scroller.id(),
        (0.0 : Float),
        clamped_y,
        smooth=false,
      )
    }
  })
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.min_width(@ui_protocol.Size::Px(58.0)),
      @ui_dsl.gap(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(22.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
        ]),
        children=[hdr_txt],
      ),
      scroller,
    ],
  )
}

///|
fn dp_time_panel(
  base_tid : String,
  draft_hour : @ui_reactive.Signal[Int32],
  draft_min : @ui_reactive.Signal[Int32],
  draft_sec : @ui_reactive.Signal[Int32],
) -> @ui_dsl.Node {
  let make_sep = fn() -> @ui_dsl.Node {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(1.0),
        @ui_dsl.h(214.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
    )
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.gap(2.0),
      @ui_dsl.align(@ui_protocol.Align::Start),
    ]),
    children=[
      dp_time_column("时", 24, draft_hour, "\{base_tid}-hour"),
      make_sep(),
      dp_time_column("分", 60, draft_min, "\{base_tid}-min"),
      make_sep(),
      dp_time_column("秒", 60, draft_sec, "\{base_tid}-sec"),
    ],
  )
}

///|
/// Naive UI-inspired Date / Time / DateTime picker with interactive calendar grid,
/// 3-column scrollable time selectors, hover/focus glow trigger bar, clear action,
/// and viewport-clamped floating popup card.
pub fn date_picker(
  value : @ui_reactive.Signal[String],
  mode~ : DatePickerMode = DatePickerMode::Date,
  placeholder? : String,
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  disabled~ : Bool = false,
  clearable~ : Bool = true,
  width? : @ui_protocol.Size,
  today? : (Int32, Int32, Int32),
  now_time? : (Int32, Int32, Int32),
  is_date_disabled? : (Int32, Int32, Int32) -> Bool,
  shortcuts~ : Array[(String, String)] = [],
  use_12_hours~ : Bool = false,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (eff_size, eff_status, disabled) = resolve_form_control(
    size, status, disabled,
  )
  let get_now = fn() { dp_resolve_now(today, now_time) }
  let (init_y, init_m, init_d, init_h, init_mi, init_s) = get_now()
  let eff_placeholder = match placeholder {
    Some(p) => p
    None =>
      match mode {
        Date => "YYYY-MM-DD"
        Time => "HH:MM:SS"
        DateTime => "YYYY-MM-DD HH:MM:SS"
      }
  }
  let eff_width = match width {
    Some(w) => w
    None =>
      match mode {
        Date => @ui_protocol.Size::Px(210.0)
        Time => @ui_protocol.Size::Px(168.0)
        DateTime => @ui_protocol.Size::Px(244.0)
      }
  }
  let base_tid = match test_id {
    Some(tid) => tid
    None =>
      match mode {
        Date => "date-picker"
        Time => "time-picker"
        DateTime => "datetime-picker"
      }
  }
  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)

  let view_year = @ui_reactive.use_signal(init_y)
  let view_month = @ui_reactive.use_signal(init_m)
  let draft_year = @ui_reactive.use_signal(init_y)
  let draft_month = @ui_reactive.use_signal(init_m)
  let draft_day = @ui_reactive.use_signal(init_d)
  let draft_has_date = @ui_reactive.use_signal(false)
  let draft_hour = @ui_reactive.use_signal(init_h)
  let draft_min = @ui_reactive.use_signal(init_mi)
  let draft_sec = @ui_reactive.use_signal(init_s)

  let sync_draft_from_value = fn() {
    let raw = value.peek()
    let (ny, nm, nd, nh, nmi, ns) = get_now()
    match mode {
      Date =>
        match parse_date_iso(raw) {
          Some((y, m, d)) => {
            view_year.set(y)
            view_month.set(m)
            draft_year.set(y)
            draft_month.set(m)
            draft_day.set(d)
            draft_has_date.set(true)
          }
          None => {
            view_year.set(ny)
            view_month.set(nm)
            draft_has_date.set(false)
          }
        }
      Time =>
        match parse_time_iso(raw) {
          Some((h, mi, s)) => {
            draft_hour.set(h)
            draft_min.set(mi)
            draft_sec.set(s)
          }
          None => {
            draft_hour.set(nh)
            draft_min.set(nmi)
            draft_sec.set(ns)
          }
        }
      DateTime =>
        match parse_datetime_iso(raw) {
          Some((y, m, d, h, mi, s)) => {
            view_year.set(y)
            view_month.set(m)
            draft_year.set(y)
            draft_month.set(m)
            draft_day.set(d)
            draft_has_date.set(true)
            draft_hour.set(h)
            draft_min.set(mi)
            draft_sec.set(s)
          }
          None =>
            match parse_date_iso(raw) {
              Some((y, m, d)) => {
                view_year.set(y)
                view_month.set(m)
                draft_year.set(y)
                draft_month.set(m)
                draft_day.set(d)
                draft_has_date.set(true)
                draft_hour.set(nh)
                draft_min.set(nmi)
                draft_sec.set(ns)
              }
              None => {
                view_year.set(ny)
                view_month.set(nm)
                draft_year.set(ny)
                draft_month.set(nm)
                draft_day.set(nd)
                draft_has_date.set(false)
                draft_hour.set(nh)
                draft_min.set(nmi)
                draft_sec.set(ns)
              }
            }
        }
    }
  }
  sync_draft_from_value()

  let commit_value = fn(next : String, close_popup : Bool) {
    value.set(next)
    on_change(next)
    if close_popup {
      open.set(false)
    }
  }

  let t0 = @ui_dsl.use_theme_peek()
  let display_txt = @ui_dsl.text_dyn(
    fn() {
      let cur = value.get()
      if cur.length() == 0 {
        eff_placeholder
      } else {
        cur
      }
    },
    size=13.5,
    color=if value.peek().length() == 0 {
      t0.text_muted
    } else {
      t0.text_primary
    },
    overflow=@ui_protocol.TextOverflow::Ellipsis,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(display_txt, fn() {
    let t = @ui_dsl.use_theme()
    let is_empty = value.get().length() == 0
    {
      font_size: 13.5,
      weight: @ui_protocol.FontWeight::Regular,
      color: if is_empty {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })

  let clear_btn_host = @ui_dsl.show(
    fn() { clearable && !disabled && value.get().length() > 0 },
    fn() {
      let x_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=t0.text_muted,
        align=@ui_protocol.TextAlign::Center,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(x_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let clear_box = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id="\{base_tid}-trigger-clear",
        children=[x_txt],
      )
      @ui_base.headless_button(clear_box, "Clear", on_press=fn() {
        draft_has_date.set(false)
        commit_value("", true)
      })
    },
  )

  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.width(eff_width),
      @ui_dsl.h(eff_size.height(@ui_dsl.use_theme_peek())),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
      @ui_dsl.visual_dyn(fn() {
        let t = @ui_dsl.use_theme()
        let is_open = !disabled && open.get()
        let is_foc = !disabled && focused.get()
        let is_active = is_open || is_foc
        let is_hov = !disabled && hovered.get()
        let st = eff_status()
        let (bc, ring_c) = match st {
          Error => (t.danger, t.danger)
          Warning => (t.warning, t.warning)
          Default =>
            (
              if is_active {
                t.border_focus
              } else if is_hov {
                t.accent_hover
              } else {
                t.border
              },
              t.border_focus,
            )
        }
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface),
          radius: Some(eff_size.radius(t)),
          border_width: Some(
            if is_active {
              (1.5 : Float)
            } else {
              (1.0 : Float)
            },
          ),
          border_color: Some(bc),
          shadow: Some(dp_focus_shadow(ring_c, is_active)),
          opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id="\{base_tid}-trigger",
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.clip_overflow(),
        ]),
        children=[display_txt],
      ),
      clear_btn_host,
      dp_suffix_icon(mode),
    ],
  )
  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let cur_val = value.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some(eff_placeholder),
      value: Some(cur_val),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
    let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
    let trig_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) => {
          let next_open = !open.peek()
          if next_open {
            sync_draft_from_value()
          }
          open.set(next_open)
        }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            let next_open = !open.peek()
            if next_open {
              sync_draft_from_value()
            }
            open.set(next_open)
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            open.set(false)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      enter_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      leave_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::FocusChange,
      trig_hid,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(enter_hid)
      @ui_protocol.unregister_handler(leave_hid)
      @ui_protocol.unregister_handler(trig_hid)
    })
  }

  let wrapper = @ui_dsl.column(width=eff_width, test_id?, children=[trigger])
  let rect_sig = @ui_dsl.use_node_rect(wrapper)
  let (panel_w, est_h) : (Float, Float) = match mode {
    Date => ((280.0 : Float), (316.0 : Float))
    Time => ((216.0 : Float), (274.0 : Float))
    DateTime => ((476.0 : Float), (360.0 : Float))
  }

  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let backdrop = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=690,
      test_id="\{base_tid}-backdrop",
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(false)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => open.set(false)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      backdrop.id(),
      @ui_protocol.EventKind::Click,
      bd_hid,
    )
    @ui_protocol.emit_bind_event(
      backdrop.id(),
      @ui_protocol.EventKind::KeyDown,
      bd_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
    backdrop
  })

  let popup_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_ty=-6.0,
    exit_sx=0.95,
    exit_sy=0.95,
    fn() {
      let make_divider_h = fn() -> @ui_dsl.Node {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(1.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
        )
      }
      let panel_children : Array[@ui_dsl.Node] = match mode {
        Date => {
          let cal = dp_calendar_panel(
            base_tid,
            view_year,
            view_month,
            draft_year,
            draft_month,
            draft_day,
            draft_has_date,
            {
              let (ny, nm, nd, _, _, _) = get_now()
              (ny, nm, nd)
            },
            is_date_disabled,
            fn(y, m, d) {
              draft_year.set(y)
              draft_month.set(m)
              draft_day.set(d)
              draft_has_date.set(true)
              commit_value(format_date_iso(y, m, d), true)
            },
          )
          let footer_btns : Array[@ui_dsl.Node] = []
          for sc in shortcuts {
            let (sc_lbl, sc_val) = sc
            footer_btns.push(
              dp_footer_button(sc_lbl, "\{base_tid}-shortcut-\{sc_lbl}", fn() {
                commit_value(sc_val, true)
              }),
            )
          }
          footer_btns.push(
            dp_footer_button("今天", "\{base_tid}-today", fn() {
              let (ny, nm, nd, _, _, _) = get_now()
              if is_date_disabled is Some(pred) && pred(ny, nm, nd) {
                return
              }
              view_year.set(ny)
              view_month.set(nm)
              draft_year.set(ny)
              draft_month.set(nm)
              draft_day.set(nd)
              draft_has_date.set(true)
              commit_value(format_date_iso(ny, nm, nd), true)
            }),
          )
          if clearable {
            footer_btns.push(
              dp_footer_button("清除", "\{base_tid}-clear", fn() {
                draft_has_date.set(false)
                commit_value("", true)
              }),
            )
          }
          [
            cal,
            make_divider_h(),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.gap(6.0),
                @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::End),
              ]),
              children=footer_btns,
            ),
          ]
        }
        Time => {
          let time_body = dp_time_panel(
            base_tid, draft_hour, draft_min, draft_sec,
          )
          let footer_btns : Array[@ui_dsl.Node] = []
          if use_12_hours {
            footer_btns.push(
              dp_footer_button_dyn(
                fn() { if draft_hour.get() >= 12 { "PM" } else { "AM" } },
                "Toggle AM/PM",
                "\{base_tid}-ampm",
                fn() {
                  let h = draft_hour.peek()
                  draft_hour.set(if h >= 12 { h - 12 } else { h + 12 })
                },
              ),
            )
          }
          footer_btns.push(
            dp_footer_button("此刻", "\{base_tid}-now", fn() {
              let (_, _, _, nh, nmi, ns) = get_now()
              draft_hour.set(nh)
              draft_min.set(nmi)
              draft_sec.set(ns)
              commit_value(format_time_iso(nh, nmi, ns), true)
            }),
          )
          if clearable {
            footer_btns.push(
              dp_footer_button("清除", "\{base_tid}-clear", fn() {
                commit_value("", true)
              }),
            )
          }
          footer_btns.push(
            dp_footer_button("确认", primary=true, "\{base_tid}-confirm", fn() {
              commit_value(
                format_time_iso(
                  draft_hour.peek(),
                  draft_min.peek(),
                  draft_sec.peek(),
                ),
                true,
              )
            }),
          )
          [
            time_body,
            make_divider_h(),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.gap(6.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::End),
              ]),
              children=footer_btns,
            ),
          ]
        }
        DateTime => {
          let preview_txt = @ui_dsl.text_dyn(
            fn() {
              format_datetime_iso(
                draft_year.get(),
                draft_month.get(),
                draft_day.get(),
                draft_hour.get(),
                draft_min.get(),
                draft_sec.get(),
              )
            },
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=t0.text_primary,
            animate=@ui_dsl.theme_transition(),
          )
          @ui_dsl.bind_text_style(preview_txt, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 13.0,
              weight: @ui_protocol.FontWeight::SemiBold,
              color: t.text_primary,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          let preview_bar = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 6.0),
              @ui_dsl.radius(6.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
              }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            test_id="\{base_tid}-preview",
            children=[preview_txt],
          )
          let cal = dp_calendar_panel(
            base_tid,
            view_year,
            view_month,
            draft_year,
            draft_month,
            draft_day,
            draft_has_date,
            {
              let (ny, nm, nd, _, _, _) = get_now()
              (ny, nm, nd)
            },
            is_date_disabled,
            fn(y, m, d) {
              draft_year.set(y)
              draft_month.set(m)
              draft_day.set(d)
              draft_has_date.set(true)
            },
          )
          let time_body = dp_time_panel(
            base_tid, draft_hour, draft_min, draft_sec,
          )
          let mid_row = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.gap(10.0),
              @ui_dsl.align(@ui_protocol.Align::Start),
            ]),
            children=[
              @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.w(252.0)]), children=[
                cal,
              ]),
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(1.0),
                  @ui_dsl.h(246.0),
                  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
                  @ui_dsl.animate(@ui_dsl.theme_transition()),
                ]),
              ),
              @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.w(188.0)]), children=[
                time_body,
              ]),
            ],
          )
          let footer_btns : Array[@ui_dsl.Node] = []
          if use_12_hours {
            footer_btns.push(
              dp_footer_button_dyn(
                fn() { if draft_hour.get() >= 12 { "PM" } else { "AM" } },
                "Toggle AM/PM",
                "\{base_tid}-ampm",
                fn() {
                  let h = draft_hour.peek()
                  draft_hour.set(if h >= 12 { h - 12 } else { h + 12 })
                },
              ),
            )
          }
          footer_btns.push(
            dp_footer_button("此刻", "\{base_tid}-now", fn() {
              let (ny, nm, nd, nh, nmi, ns) = get_now()
              if is_date_disabled is Some(pred) && pred(ny, nm, nd) {
                return
              }
              view_year.set(ny)
              view_month.set(nm)
              draft_year.set(ny)
              draft_month.set(nm)
              draft_day.set(nd)
              draft_has_date.set(true)
              draft_hour.set(nh)
              draft_min.set(nmi)
              draft_sec.set(ns)
              commit_value(format_datetime_iso(ny, nm, nd, nh, nmi, ns), true)
            }),
          )
          if clearable {
            footer_btns.push(
              dp_footer_button("清除", "\{base_tid}-clear", fn() {
                draft_has_date.set(false)
                commit_value("", true)
              }),
            )
          }
          footer_btns.push(
            dp_footer_button("确认", primary=true, "\{base_tid}-confirm", fn() {
              draft_has_date.set(true)
              commit_value(
                format_datetime_iso(
                  draft_year.peek(),
                  draft_month.peek(),
                  draft_day.peek(),
                  draft_hour.peek(),
                  draft_min.peek(),
                  draft_sec.peek(),
                ),
                true,
              )
            }),
          )
          [
            preview_bar,
            mid_row,
            make_divider_h(),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.gap(6.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::End),
              ]),
              children=footer_btns,
            ),
          ]
        }
      }
      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=700,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(panel_w),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(8.0),
          @ui_dsl.radius(8.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=8.0,
              blur=24.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.24),
            ),
          ),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="\{base_tid}-panel",
        children=panel_children,
      )
      @ui_dsl.bind_layout_style(panel, fn() {
        let r = rect_sig.get()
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
        let mut left_px = r.x
        let max_left = vp_w - panel_w - (8.0 : Float)
        if left_px > max_left {
          left_px = max_left
        }
        if left_px < (8.0 : Float) {
          left_px = (8.0 : Float)
        }
        let below_top = r.y + r.height + (6.0 : Float)
        let above_top = r.y - est_h - (6.0 : Float)
        let mut top_px = if below_top + est_h > vp_h - (8.0 : Float) &&
          r.y > est_h + (12.0 : Float) {
          above_top
        } else {
          below_top
        }
        let max_top = vp_h - est_h - (8.0 : Float)
        if top_px > max_top {
          top_px = max_top
        }
        if top_px < (8.0 : Float) {
          top_px = (8.0 : Float)
        }
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(left_px),
          top: Some(top_px),
        }
      })
      let panel_hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => open.set(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::Click,
        panel_hid,
      )
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::KeyDown,
        panel_hid,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(panel_hid)
      })
      animate_enter_zoom(
        panel,
        from_opacity=0.0,
        from_ty=-6.0,
        from_sx=0.95,
        from_sy=0.95,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=160.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      panel
    },
  )

  @ui_dsl.group(children=[wrapper, backdrop_layer, popup_layer])
}

///|
/// Naive UI-inspired 3-column scrollable `HH:MM:SS` TimePicker.
pub fn time_picker(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "HH:MM:SS",
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  disabled~ : Bool = false,
  clearable~ : Bool = true,
  use_12_hours~ : Bool = false,
  width? : @ui_protocol.Size,
  now_time? : (Int32, Int32, Int32),
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  date_picker(
    value,
    mode=DatePickerMode::Time,
    placeholder~,
    size?,
    status?,
    disabled~,
    clearable~,
    use_12_hours~,
    width?,
    now_time?,
    test_id?,
    on_change~,
  )
}

///|
/// Naive UI-inspired combined `YYYY-MM-DD HH:MM:SS` DateTimePicker.
pub fn datetime_picker(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "YYYY-MM-DD HH:MM:SS",
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  disabled~ : Bool = false,
  clearable~ : Bool = true,
  width? : @ui_protocol.Size,
  today? : (Int32, Int32, Int32),
  now_time? : (Int32, Int32, Int32),
  is_date_disabled? : (Int32, Int32, Int32) -> Bool,
  shortcuts~ : Array[(String, String)] = [],
  use_12_hours~ : Bool = false,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  date_picker(
    value,
    mode=DatePickerMode::DateTime,
    placeholder~,
    size?,
    status?,
    disabled~,
    clearable~,
    width?,
    today?,
    now_time?,
    is_date_disabled?,
    shortcuts~,
    use_12_hours~,
    test_id?,
    on_change~,
  )
}
