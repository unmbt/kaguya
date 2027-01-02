///|
/// Phase 21D (`T21-10`): General Naive UI parity widgets — `button_group`,
/// `avatar_group`, `icon_wrapper`, `typography` (`typo_text` / `typo_heading`),
/// and `ellipsis` with automatic hover tooltip.

///|
/// Joined horizontal or vertical `button_group` (`NButtonGroup`) with collapsed seams.
pub fn button_group(
  children : Array[@ui_dsl.Node],
  vertical~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let n = children.length()
  if n > 1 {
    for i in 0..<n {
      let cid = children[i].id()
      if i > 0 && i < n - 1 {
        register_joined_radius(cid, (0.0 : Float))
        @ui_protocol.emit_set_visual(cid, {
          ..@ui_protocol.VisualStyle::empty(),
          radius: Some((0.0 : Float)),
        })
      }
      if i > 0 {
        @ui_protocol.emit_set_layout(cid, {
          ..@ui_protocol.LayoutStyle::empty(),
          margin: Some(
            if vertical {
              @ui_protocol.Edge::only(top=(-1.0 : Float))
            } else {
              @ui_protocol.Edge::only(left=(-1.0 : Float))
            },
          ),
        })
      }
    }
  }
  if vertical {
    @ui_dsl.column(gap=0.0, test_id?, children~)
  } else {
    @ui_dsl.row(gap=0.0, align=@ui_protocol.Align::Center, test_id?, children~)
  }
}

///|
/// Member item descriptor for `avatar_group`.
#derive(Eq, Debug)
pub(all) struct AvatarGroupItem {
  name : String
  image_rgba : Bytes?
  image_width : Int32
  image_height : Int32
}

///|
/// Construct an `AvatarGroupItem` with initials or optional decoded RGBA bytes.
pub fn AvatarGroupItem::new(
  name~ : String,
  image_rgba? : Bytes,
  image_width~ : Int32 = 0,
  image_height~ : Int32 = 0,
) -> AvatarGroupItem {
  { name, image_rgba, image_width, image_height, }
}

///|
/// Overlapping stack of avatars (`NAvatarGroup`) with automatic `+N` overflow badge.
pub fn avatar_group(
  items : Array[AvatarGroupItem],
  max~ : Int32 = 5,
  size~ : Float = 36.0,
  round~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
  let limit = if max < 1 { 1 } else { max }
  let shown_count = if items.length() > limit { limit } else { items.length() }
  let overflow = items.length() - shown_count
  let t0 = @ui_dsl.use_theme_peek()
  let rad = if round { size * (0.5 : Float) } else { t0.radius_md }
  let overlap = -(size * (0.28 : Float))
  let nodes : Array[@ui_dsl.Node] = []
  for i in 0..<shown_count {
    let it = items[i]
    let av = avatar(
      it.name,
      image_rgba?=it.image_rgba,
      img_width=it.image_width,
      img_height=it.image_height,
      size~,
      round~,
    )
    let wrap = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.radius(rad),
        @ui_dsl.border_dyn(fn() {
          ((2.0 : Float), @ui_dsl.use_theme().bg_surface)
        }),
        @ui_dsl.margin_edge(
          if i > 0 {
            @ui_protocol.Edge::only(left=overlap)
          } else {
            @ui_protocol.Edge::all(0.0)
          },
        ),
      ]),
      children=[av],
    )
    nodes.push(wrap)
  }
  if overflow > 0 {
    let rest_txt = @ui_dsl.text(
      "+\{overflow}",
      size=size * (0.34 : Float),
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_primary,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(rest_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: size * (0.34 : Float),
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let badge_node = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(size),
        @ui_dsl.h(size),
        @ui_dsl.radius(rad),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() {
          ((2.0 : Float), @ui_dsl.use_theme().bg_surface)
        }),
        @ui_dsl.margin_edge(@ui_protocol.Edge::only(left=overlap)),
      ]),
      test_id?=test_id.map(fn(p) { "\{p}-overflow" }),
      children=[rest_txt],
    )
    nodes.push(badge_node)
  }
  @ui_dsl.row(
    gap=0.0,
    align=@ui_protocol.Align::Center,
    test_id?,
    children=nodes,
  )
}

///|
/// Naive UI `NIconWrapper`: tinted square/rounded badge wrapping any icon node.
pub fn icon_wrapper(
  children : @ui_dsl.Node,
  size~ : Float = 28.0,
  border_radius~ : Float = 6.0,
  color? : @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(size),
      @ui_dsl.h(size),
      @ui_dsl.radius(border_radius),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_dyn(fn() {
        match color {
          Some(c) => c
          None => @ui_dsl.use_theme().accent_primary
        }
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?,
    children=[children],
  )
  node
}

///|
/// Semantic tone for `typo_text` and `typo_heading`.
#derive(Eq, Debug)
pub(all) enum TypographyTone {
  Default
  Primary
  Info
  Success
  Warning
  Danger
}

///|
fn typo_resolve_color(
  tone : TypographyTone,
  depth : Int32,
  t : @ui_dsl.ThemeTokens,
) -> @ui_protocol.Color {
  match tone {
    Primary => t.accent_primary
    Info => t.info
    Success => t.success
    Warning => t.warning
    Danger => t.danger
    Default =>
      if depth >= 3 {
        t.text_muted
      } else if depth == 2 {
        t.text_secondary
      } else {
        t.text_primary
      }
  }
}

///|
/// Naive UI `NText` semantic typography span supporting `tone`, `depth` (1..3),
/// `strong`, `underline`, `delete` (strikethrough bar), and inline `code` chip styling.
pub fn typo_text(
  content : String,
  tone~ : TypographyTone = TypographyTone::Default,
  depth~ : Int32 = 1,
  strong~ : Bool = false,
  underline~ : Bool = false,
  delete~ : Bool = false,
  code~ : Bool = false,
  size~ : Float = 14.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let w = if strong {
    @ui_protocol.FontWeight::SemiBold
  } else {
    @ui_protocol.FontWeight::Regular
  }
  let txt = @ui_dsl.text(
    content,
    size=if code { size - (1.0 : Float) } else { size },
    weight=w,
    color=typo_resolve_color(tone, depth, t0),
    monospace=code,
    animate=@ui_dsl.theme_transition(),
    test_id?=if code || underline || delete { None } else { test_id },
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: if code {
        size - (1.0 : Float)
      } else {
        size
      },
      weight: w,
      color: typo_resolve_color(tone, depth, t),
      align: @ui_protocol.TextAlign::Left,
      monospace: code,
    }
  })
  if code {
    return @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(6.0, 2.0),
        @ui_dsl.radius(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      ]),
      test_id?,
      children=[txt],
    )
  }
  if underline || delete {
    let line = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
        @ui_dsl.left(0.0),
        @ui_dsl.right(0.0),
        @ui_dsl.h(1.0),
        @ui_dsl.pointer_events_none(),
        if delete {
          @ui_dsl.top(size * (0.55 : Float))
        } else {
          @ui_dsl.bottom(0.0)
        },
        @ui_dsl.bg_dyn(fn() {
          typo_resolve_color(tone, depth, @ui_dsl.use_theme())
        }),
      ]),
      children=[],
    )
    return @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      ]),
      test_id?,
      children=[txt, line],
    )
  }
  txt
}

///|
/// Naive UI `NH1`..`NH6` semantic heading with optional leading colored `prefix_bar`.
pub fn typo_heading(
  content : String,
  level~ : Int32 = 2,
  prefix_bar~ : Bool = false,
  tone~ : TypographyTone = TypographyTone::Default,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let sz : Float = match level {
    1 => 26.0
    2 => 20.0
    3 => 17.0
    4 => 15.0
    5 => 14.0
    _ => 13.0
  }
  let txt = @ui_dsl.text(
    content,
    size=sz,
    weight=@ui_protocol.FontWeight::Bold,
    color=typo_resolve_color(tone, 1, t0),
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: sz,
      weight: @ui_protocol.FontWeight::Bold,
      color: typo_resolve_color(tone, 1, t),
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let node = if prefix_bar {
    let bar = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(4.0),
        @ui_dsl.h(sz),
        @ui_dsl.radius(2.0),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          match tone {
            Default => t.accent_primary
            _ => typo_resolve_color(tone, 1, t)
          }
        }),
      ]),
      children=[],
    )
    @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, test_id?, children=[
      bar, txt,
    ])
  } else {
    @ui_dsl.row(test_id?, children=[txt])
  }
  @ui_dsl.with_semantics(
    node,
    role=@ui_protocol.A11yRole::Heading,
    label=content,
  )
}

///|
fn estimate_text_natural_width(content : String, font_size : Float) -> Float {
  let mut w : Float = 0.0
  for ch in content {
    let cp = ch.to_int()
    if cp > 0x2E7F {
      w = w + font_size
    } else if ch == ' ' ||
      ch == 'i' ||
      ch == 'l' ||
      ch == 'I' ||
      ch == '.' ||
      ch == ',' {
      w = w + font_size * (0.34 : Float)
    } else if ch == 'm' || ch == 'w' || ch == 'M' || ch == 'W' {
      w = w + font_size * (0.82 : Float)
    } else {
      w = w + font_size * (0.56 : Float)
    }
  }
  w
}

///|
/// Naive UI `NEllipsis`: width-constrained text that truncates with `…` (or `line_clamp`
/// max height) and automatically reveals the full text in a hover `tooltip` only when
/// the text actually overflows its measured container bounds.
pub fn ellipsis(
  content : String,
  max_width~ : Float = 240.0,
  line_clamp~ : Int32 = 1,
  show_tooltip~ : Bool = true,
  size~ : Float = 14.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let clamp_lines = if line_clamp < 1 { 1 } else { line_clamp }
  let txt = @ui_dsl.text(
    content,
    size~,
    color=t0.text_primary,
    overflow=if clamp_lines == 1 {
      @ui_protocol.TextOverflow::Ellipsis
    } else {
      @ui_protocol.TextOverflow::Wrap
    },
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let max_h = Float::from_int(clamp_lines) * size * (1.45 : Float)
  let clip_mask = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.max_width(@ui_protocol.Size::Px(max_width)),
      @ui_dsl.max_height(@ui_protocol.Size::Px(max_h)),
      @ui_dsl.clip_overflow(),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[txt],
  )
  let box_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.max_width(@ui_protocol.Size::Px(max_width)),
    ]),
    test_id?=if show_tooltip { None } else { test_id },
    children=[clip_mask],
  )
  if !show_tooltip {
    return box_node
  }
  let box_rect = @ui_dsl.use_node_rect(box_node)
  let txt_rect = @ui_dsl.use_node_rect(txt)
  let est_natural_w = estimate_text_natural_width(content, size)
  let is_overflowing = fn() -> Bool {
    let br = box_rect.get()
    let tr = txt_rect.get()
    let eff_w = if br.width > (1.0 : Float) { br.width } else { max_width }
    if clamp_lines > 1 {
      let multi_cap = eff_w * Float::from_int(clamp_lines)
      tr.height > max_h + (1.0 : Float) ||
      est_natural_w > multi_cap - (2.0 : Float)
    } else {
      tr.width > eff_w + (1.0 : Float) || est_natural_w > eff_w - (2.0 : Float)
    }
  }
  let tip_open = @ui_reactive.use_signal(false)
  let _ = @ui_reactive.use_effect(fn() {
    if !is_overflowing() && tip_open.peek() {
      tip_open.set(false)
    }
  })
  popover(
    open=tip_open,
    placement=@ui_base.FloatingPlacement::Top,
    trigger_mode=PopoverTrigger::Hover,
    show_arrow=true,
    delay_ms=120.0,
    on_open_change=fn(next_open) {
      if next_open && !@ui_reactive.untracked(is_overflowing) {
        tip_open.set(false)
      }
    },
    test_id?,
    trigger=fn() { box_node },
    content=fn() {
      let tip_txt = @ui_dsl.text(
        content,
        size=12.5,
        color=t0.text_primary,
        overflow=@ui_protocol.TextOverflow::Wrap,
      )
      @ui_dsl.bind_text_style(tip_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 12.5,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.max_width(@ui_protocol.Size::Px(320.0)),
        ]),
        children=[tip_txt],
      )
    },
  )
}
