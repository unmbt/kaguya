///|
/// Phase 15A: High-density desktop productivity widgets built on `ui_base`,
/// `ui_dsl`, and `ui_reactive`.

///|
#derive(Eq, Debug)
pub(all) enum DrawerSide {
  Left
  Right
  Top
  Bottom
}

///|
#derive(Eq, Debug)
pub(all) enum ToastVariant {
  Info
  Success
  Warning
  Danger
}

///|
/// Screen anchor placement for `toast_host`.
#derive(Eq, Debug)
pub(all) enum ToastPlacement {
  TopCenter
  TopRight
  BottomRight
}

///|
#derive(Eq, Debug)
pub(all) struct ToastItem {
  id : Int32
  title : String
  description : String
  variant : ToastVariant
  duration_ms : Double
  closable : Bool
}

///|
pub struct ToastStore {
  items : @ui_reactive.Signal[Array[ToastItem]]
  priv mut next_id : Int32
}

///|
pub fn ToastStore::new() -> ToastStore {
  { items: @ui_reactive.use_signal([]), next_id: 1, }
}

///|
pub fn ToastStore::items_signal(
  self : ToastStore,
) -> @ui_reactive.Signal[Array[ToastItem]] {
  self.items
}

///|
pub fn ToastStore::push(
  self : ToastStore,
  title : String,
  description~ : String = "",
  variant~ : ToastVariant = ToastVariant::Info,
  duration_ms~ : Double = 3000.0,
  closable~ : Bool = true,
) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  self.items.update(fn(arr) {
    let next = arr.copy()
    next.push({ id, title, description, variant, duration_ms, closable, })
    while next.length() > 5 {
      let _ = next.remove(0)
    }
    next
  })
  id
}

///|
pub fn ToastStore::dismiss(self : ToastStore, id : Int32) -> Unit {
  self.items.update(fn(arr) {
    let out : Array[ToastItem] = []
    for item in arr {
      if item.id != id {
        out.push(item)
      }
    }
    out
  })
}

///|
pub fn ToastStore::clear(self : ToastStore) -> Unit {
  self.items.set([])
}

///|
fn toast_variant_accent(
  variant : ToastVariant,
  t : @ui_dsl.ThemeTokens,
) -> @ui_protocol.Color {
  match variant {
    Info => t.accent_primary
    Success => t.success
    Warning => t.warning
    Danger => t.danger
  }
}

///|
fn toast_variant_glyph(variant : ToastVariant) -> String {
  match variant {
    Info => "i"
    Success => "✓"
    Warning => "!"
    Danger => "×"
  }
}

///|
fn bind_toast_auto_dismiss(store : ToastStore) -> Unit {
  let remaining : Map[Int32, Double] = Map([])
  let timer_active : Ref[Bool] = Ref(false)
  let _ = @ui_reactive.use_effect(fn() {
    let current = store.items_signal().get()
    let mut has_timed = false
    for item in current {
      if item.duration_ms > 0.0 {
        has_timed = true
        break
      }
    }
    if has_timed && !timer_active.val {
      timer_active.val = true
      @ui_protocol.begin_frame_timer()
    } else if !has_timed && timer_active.val {
      timer_active.val = false
      @ui_protocol.end_frame_timer()
    }
  })
  @ui_reactive.on_cleanup(fn() {
    if timer_active.val {
      timer_active.val = false
      @ui_protocol.end_frame_timer()
    }
  })
  @ui_dsl.on_frame_step(fn(dt_ms) {
    if dt_ms <= 0.0 {
      return
    }
    let current = store.items.peek()
    if current.length() == 0 {
      if remaining.length() > 0 {
        remaining.clear()
      }
      return
    }
    let active_ids : Map[Int32, Bool] = Map([])
    let expired : Array[Int32] = []
    for item in current {
      active_ids[item.id] = true
      if item.duration_ms <= 0.0 {
        continue
      }
      let left = match remaining.get(item.id) {
        Some(v) => v - dt_ms
        None => item.duration_ms - dt_ms
      }
      if left <= 0.0 {
        expired.push(item.id)
        remaining.remove(item.id)
      } else {
        remaining[item.id] = left
      }
    }
    let stale : Array[Int32] = []
    remaining.each(fn(k, _) { if !active_ids.contains(k) { stale.push(k) } })
    for k in stale {
      remaining.remove(k)
    }
    for id in expired {
      store.dismiss(id)
    }
  })
}

///|
fn toast_icon_badge(
  variant : ToastVariant,
  size_px~ : Float = 22.0,
  glyph_size~ : Float = 12.0,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let glyph = @ui_dsl.text(
    toast_variant_glyph(variant),
    size=glyph_size,
    weight=@ui_protocol.FontWeight::Bold,
    color=t0.text_on_accent,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: glyph_size,
      weight: @ui_protocol.FontWeight::Bold,
      color: t.text_on_accent,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let badge_node = @ui_dsl.row(
    width=@ui_protocol.Size::Px(size_px),
    height=@ui_protocol.Size::Px(size_px),
    flex_shrink=0.0,
    radius=999.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=toast_variant_accent(variant, t0),
    animate=@ui_dsl.theme_transition(),
    children=[glyph],
  )
  @ui_dsl.bind_visual_style(badge_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(toast_variant_accent(variant, t)),
      radius: Some((999.0 : Float)),
    }
  })
  badge_node
}

///|
fn toast_close_button(id : Int32, on_dismiss : () -> Unit) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let glyph = @ui_dsl.text(
    "×",
    size=14.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let close_node = @ui_dsl.row(
    width=@ui_protocol.Size::Px(22.0),
    height=@ui_protocol.Size::Px(22.0),
    flex_shrink=0.0,
    radius=999.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    test_id="toast-dismiss-\{id}",
    children=[glyph],
  )
  @ui_base.headless_button(
    close_node,
    "Dismiss notification",
    on_press=on_dismiss,
  )
}

///|
/// Global Naive UI-inspired notification & toast host with 120Hz enter/exit transitions,
/// auto-dismiss countdown progress bar, and configurable screen placement.
pub fn toast_host(
  store : ToastStore,
  placement~ : ToastPlacement = ToastPlacement::TopRight,
  top_offset~ : Float = 72.0,
  test_id? : String,
) -> @ui_dsl.Node {
  bind_toast_auto_dismiss(store)
  let is_center = placement == ToastPlacement::TopCenter
  let (enter_tx, enter_ty, exit_tx, exit_ty) : (Float, Float, Float, Float) = match
    placement {
    TopCenter => (0.0, -14.0, 0.0, -14.0)
    TopRight | BottomRight => (36.0, 0.0, 36.0, 0.0)
  }
  let list = @ui_dsl.for_each(
    fn() { store.items.get() },
    key=fn(item) { item.id },
    fn(item) {
      let t0 = @ui_dsl.use_theme_peek()
      let title_node = @ui_dsl.text(
        item.title,
        size=13.5,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(title_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.5,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let text_children : Array[@ui_dsl.Node] = [title_node]
      if item.description.length() > 0 {
        let desc_node = @ui_dsl.text(
          item.description,
          size=12.5,
          color=t0.text_secondary,
          animate=@ui_dsl.theme_transition(),
        )
        @ui_dsl.bind_text_style(desc_node, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.5,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_secondary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        text_children.push(desc_node)
      }
      let text_col = @ui_dsl.column(
        gap=3.0,
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        children=text_children,
      )
      let row_children : Array[@ui_dsl.Node] = [
        toast_icon_badge(item.variant, size_px=22.0, glyph_size=12.0),
        text_col,
      ]
      if item.closable {
        row_children.push(
          toast_close_button(item.id, fn() { store.dismiss(item.id) }),
        )
      }
      let content_row = @ui_dsl.row(
        width=if is_center {
          @ui_protocol.Size::Auto
        } else {
          @ui_protocol.Size::Fill
        },
        padding=@ui_protocol.Edge::symmetric(
          vertical=if is_center { (10.0 : Float) } else { (12.0 : Float) },
          horizontal=14.0,
        ),
        gap=10.0,
        align=if item.description.length() > 0 {
          @ui_protocol.Align::Start
        } else {
          @ui_protocol.Align::Center
        },
        children=row_children,
      )
      let card_children : Array[@ui_dsl.Node] = [content_row]
      if item.duration_ms > 0.0 {
        let progress_bar = @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(2.0),
          bg=toast_variant_accent(item.variant, t0),
          children=[],
        )
        @ui_dsl.bind_visual_style(progress_bar, fn() {
          let t = @ui_dsl.use_theme()
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(toast_variant_accent(item.variant, t)),
          }
        })
        @ui_protocol.emit_set_transition(
          progress_bar.id(),
          0xFFFFU,
          @ui_protocol.Transition::Instant,
        )
        @ui_protocol.emit_set_transform(
          progress_bar.id(),
          @ui_protocol.Transform2D::scale(1.0, 1.0),
        )
        @ui_dsl.on_mounted(fn() {
          @ui_protocol.emit_set_transition(
            progress_bar.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=Float::from_double(item.duration_ms),
              easing=@ui_protocol.Easing::Linear,
            ),
          )
          @ui_protocol.emit_set_transform(
            progress_bar.id(),
            @ui_protocol.Transform2D::scale(0.0, 1.0),
          )
        })
        card_children.push(progress_bar)
      }
      let card_props : Array[@ui_dsl.StyleProp] = [
        @ui_dsl.radius(12.0),
        @ui_dsl.clip_overflow(),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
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
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]
      if is_center {
        card_props.push(@ui_dsl.max_width(@ui_protocol.Size::Px(460.0)))
        card_props.push(@ui_dsl.align_self(@ui_protocol.Align::Center))
      } else {
        card_props.push(@ui_dsl.w(340.0))
      }
      let card = @ui_dsl.column(
        style=@ui_dsl.Style::of(card_props),
        test_id="toast-\{item.id}",
        children=card_children,
      )
      @ui_protocol.emit_set_semantics(card.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Alert),
        label: Some(item.title),
        state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_POLITE),
      })
      card
    },
    gap=10.0,
    stagger_ms=25.0,
    enter_tx~,
    enter_ty~,
    enter_transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.24,
      bounce=0.10,
    ),
    exit_tx~,
    exit_ty~,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=180.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
  )
  match placement {
    TopRight =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=top_offset,
        right=20.0,
        z_index=900,
        align=@ui_protocol.Align::End,
        test_id?,
        children=[list],
      )
    TopCenter =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=top_offset,
        left=0.0,
        right=0.0,
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        z_index=910,
        test_id?,
        children=[list],
      )
    BottomRight =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        right=20.0,
        bottom=20.0,
        z_index=900,
        align=@ui_protocol.Align::End,
        test_id?,
        children=[list],
      )
  }
}

///|
/// Compact Naive UI-inspired floating `Message` host anchored at `TopCenter`.
/// Renders sleek pill messages with semantic icon circles, smooth slide-down enter
/// and slide-up exit transitions, and automatic frame-step expiration.
pub fn message_host(
  store : ToastStore,
  top_offset~ : Float = 72.0,
  test_id? : String,
) -> @ui_dsl.Node {
  bind_toast_auto_dismiss(store)
  let list = @ui_dsl.for_each(
    fn() { store.items.get() },
    key=fn(item) { item.id },
    fn(item) {
      let t0 = @ui_dsl.use_theme_peek()
      let msg_text = if item.description.length() > 0 {
        "\{item.title} — \{item.description}"
      } else {
        item.title
      }
      let label_node = @ui_dsl.text(
        msg_text,
        size=13.5,
        weight=@ui_protocol.FontWeight::Medium,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(label_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.5,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let label_wrap = @ui_dsl.column(min_width=@ui_protocol.Size::Px(0.0), children=[
        label_node,
      ])
      let pill_children : Array[@ui_dsl.Node] = [
        toast_icon_badge(item.variant, size_px=18.0, glyph_size=11.0),
        label_wrap,
      ]
      if item.closable {
        pill_children.push(
          toast_close_button(item.id, fn() { store.dismiss(item.id) }),
        )
      }
      let pill = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(14.0, 9.0),
          @ui_dsl.gap(8.0),
          @ui_dsl.radius(10.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.align_self(@ui_protocol.Align::Center),
          @ui_dsl.max_width(@ui_protocol.Size::Px(460.0)),
          @ui_dsl.clip_overflow(),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=6.0,
              blur=16.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.20),
            ),
          ),
          @ui_dsl.animate_layout(),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="message-\{item.id}",
        children=pill_children,
      )
      @ui_protocol.emit_set_semantics(pill.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Alert),
        label: Some(msg_text),
        state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_POLITE),
      })
      pill
    },
    gap=8.0,
    enter_tx=0.0,
    enter_ty=-14.0,
    enter_transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.22,
      bounce=0.10,
    ),
    exit_tx=0.0,
    exit_ty=-14.0,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=160.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
  )
  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Fixed,
    top=top_offset,
    left=0.0,
    right=0.0,
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Center,
    z_index=910,
    test_id?,
    children=[list],
  )
}

///|
/// Resizable two-pane workspace splitter with minimum size and collapse toggle.
pub fn split_pane(
  ratio : @ui_reactive.Signal[Float],
  first : () -> @ui_dsl.Node,
  second : () -> @ui_dsl.Node,
  vertical~ : Bool = false,
  min_ratio~ : Float = 0.15,
  max_ratio~ : Float = 0.85,
  collapsed? : @ui_reactive.Signal[Bool],
  test_id? : String,
) -> @ui_dsl.Node {
  let is_collapsed = match collapsed {
    Some(sig) => sig
    None => @ui_reactive.use_signal(false)
  }
  let clamp_ratio = fn(v : Float) -> Float {
    if v < min_ratio {
      min_ratio
    } else if v > max_ratio {
      max_ratio
    } else {
      v
    }
  }
  let handle = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
    ]),
    width=if vertical {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(6.0)
    },
    height=if vertical {
      @ui_protocol.Size::Px(6.0)
    } else {
      @ui_protocol.Size::Fill
    },
    test_id=match test_id {
      Some(tid) => "\{tid}-handle"
      None => "split-pane-handle"
    },
    children=[],
  )
  let handle_hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) =>
        if key_code == @ui_protocol.KEY_LEFT || key_code == @ui_protocol.KEY_UP {
          ratio.set(clamp_ratio(ratio.peek() - 0.05))
        } else if key_code == @ui_protocol.KEY_RIGHT ||
          key_code == @ui_protocol.KEY_DOWN {
          ratio.set(clamp_ratio(ratio.peek() + 0.05))
        } else if key_code == @ui_protocol.KEY_ENTER {
          is_collapsed.update(fn(c) { !c })
        }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    handle.id,
    @ui_protocol.EventKind::KeyDown,
    handle_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(handle_hid)
    @ui_protocol.emit_bind_event(
      handle.id,
      @ui_protocol.EventKind::KeyDown,
      @ui_protocol.HandlerId::new(0U),
    )
  })
  let first_pane = @ui_dsl.show(fn() { !is_collapsed.get() }, fn() {
    let p = @ui_dsl.column(flex_grow=ratio.peek(), children=[first()])
    @ui_dsl.bind_layout_style(p, fn() {
      {
        ..@ui_protocol.LayoutStyle::empty(),
        flex_grow: Some(clamp_ratio(ratio.get())),
      }
    })
    p
  })
  let second_pane = @ui_dsl.column(flex_grow=(1.0 : Float) - ratio.peek(), children=[
    second(),
  ])
  @ui_dsl.bind_layout_style(second_pane, fn() {
    {
      ..@ui_protocol.LayoutStyle::empty(),
      flex_grow: Some(
        if is_collapsed.get() {
          (1.0 : Float)
        } else {
          (1.0 : Float) - clamp_ratio(ratio.get())
        },
      ),
    }
  })
  if vertical {
    @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      test_id?,
      children=[first_pane, handle, second_pane],
    )
  } else {
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      test_id?,
      children=[first_pane, handle, second_pane],
    )
  }
}

///|
fn animate_enter_zoom(
  node : @ui_dsl.Node,
  from_opacity~ : Float = 0.0,
  from_tx~ : Float = 0.0,
  from_ty~ : Float = 0.0,
  from_sx~ : Float = 1.0,
  from_sy~ : Float = 1.0,
  delay_ms~ : Float = 0.0,
  transition~ : @ui_protocol.Transition = @ui_protocol.Transition::Tween(
    duration_ms=150.0,
    easing=@ui_protocol.Easing::EaseOut,
  ),
) -> Unit {
  let has_opacity = from_opacity >= (0.0 : Float)
  let has_transform = from_tx != (0.0 : Float) ||
    from_ty != (0.0 : Float) ||
    from_sx != (1.0 : Float) ||
    from_sy != (1.0 : Float)
  @ui_protocol.emit_set_transition(
    node.id(),
    0U,
    @ui_protocol.Transition::Instant,
  )
  if has_opacity {
    @ui_protocol.emit_set_visual(node.id(), {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some(from_opacity),
      transition_delay_ms: Some(delay_ms),
    })
  } else if delay_ms > (0.0 : Float) {
    @ui_protocol.emit_set_visual(node.id(), {
      ..@ui_protocol.VisualStyle::empty(),
      transition_delay_ms: Some(delay_ms),
    })
  }
  if has_transform {
    @ui_protocol.emit_set_transform(
      node.id(),
      @ui_protocol.Transform2D::translate_scale(
        from_tx, from_ty, from_sx, from_sy,
      ),
    )
  }
  @ui_protocol.emit_set_transition(node.id(), 0xFFFFU, transition)
  if has_opacity {
    @ui_protocol.emit_set_visual(node.id(), {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((1.0 : Float)),
      transition_delay_ms: Some(delay_ms),
    })
  }
  if has_transform {
    @ui_protocol.emit_set_transform_with_velocity(
      node.id(),
      @ui_protocol.Transform2D::identity(),
      delay_ms~,
    )
  }
}

///|
fn desktop_close_icon_button(
  label~ : String = "Close",
  size_px~ : Float = 30.0,
  glyph_size~ : Float = 20.0,
  radius_px~ : Float = 6.0,
  test_id? : String,
  on_press~ : () -> Unit,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let glyph = @ui_dsl.text(
    "×",
    size=glyph_size,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_secondary,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_protocol.Transition::snappy(),
  )
  @ui_dsl.bind_text_style(glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: glyph_size,
      weight: @ui_protocol.FontWeight::Medium,
      color: if hovered.get() {
        t.text_primary
      } else {
        t.text_secondary
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let close_box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(size_px),
      @ui_dsl.h(size_px),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.radius(radius_px),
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
    test_id?,
    children=[glyph],
  )
  let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
  let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
  @ui_protocol.emit_bind_event(
    close_box.id(),
    @ui_protocol.EventKind::PointerEnter,
    enter_hid,
  )
  @ui_protocol.emit_bind_event(
    close_box.id(),
    @ui_protocol.EventKind::PointerLeave,
    leave_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(enter_hid)
    @ui_protocol.unregister_handler(leave_hid)
  })
  @ui_base.headless_button(close_box, label, on_press~)
}

///|
fn desktop_menu_item_row(
  mi : @ui_base.HeadlessMenuItem,
  items : Array[MenuActionItem],
  highlighted : () -> Bool,
  tid : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let mut shortcut = ""
  let mut destructive = false
  for item in items {
    if item.id == mi.id {
      shortcut = item.shortcut
      destructive = item.destructive
    }
  }
  let label_node = @ui_dsl.text(
    mi.label,
    size=13.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=if destructive { t0.danger } else { t0.text_primary },
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(label_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: if destructive {
        t.danger
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let row_children : Array[@ui_dsl.Node] = [label_node]
  if shortcut.length() > 0 {
    let sc_node = @ui_dsl.text(
      shortcut,
      size=11.5,
      weight=@ui_protocol.FontWeight::Regular,
      color=t0.text_muted,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(sc_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Right,
        monospace: false,
      }
    })
    row_children.push(sc_node)
  }
  let hovered = @ui_reactive.use_signal(false)
  let row_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(10.0, 7.0),
      @ui_dsl.radius(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.gap(16.0),
      @ui_dsl.cursor(
        if mi.disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
      @ui_dsl.opacity(if mi.disabled { (0.45 : Float) } else { (1.0 : Float) }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if (highlighted() || hovered.get()) && !mi.disabled {
          t.bg_surface_secondary
        } else {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id=tid,
    children=row_children,
  )
  if !mi.disabled {
    let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
    let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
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
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(enter_hid)
      @ui_protocol.unregister_handler(leave_hid)
    })
  }
  row_node
}

///|
/// Slide-over Drawer / Sheet (`Left` / `Right` / `Top` / `Bottom`) with Naive UI-grade
/// backdrop mask, 120Hz directional spring enter & Tween exit transitions, and `Escape` dismissal.
pub fn drawer(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "",
  side~ : DrawerSide = DrawerSide::Right,
  size~ : Float = 360.0,
  show_mask~ : Bool = true,
  mask_closable~ : Bool = true,
  close_on_esc~ : Bool = true,
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let close = fn() {
    if open.peek() {
      open.set(false)
      on_close()
    }
  }
  let (dir_tx, dir_ty) : (Float, Float) = match side {
    Left => (-size, (0.0 : Float))
    Right => (size, (0.0 : Float))
    Top => ((0.0 : Float), -size)
    Bottom => ((0.0 : Float), size)
  }
  let mask_tid = match test_id {
    Some(tid) => Some("\{tid}-mask")
    None => None
  }
  let close_tid = match test_id {
    Some(tid) => Some("\{tid}-close")
    None => None
  }
  let layers : Array[@ui_dsl.Node] = []
  if show_mask {
    layers.push(
      @ui_dsl.show(
        fn() { open.get() },
        exit_transition=@ui_protocol.Transition::Tween(
          duration_ms=180.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
        exit_opacity=0.0,
        exit_tx=0.0,
        exit_ty=0.0,
        fn() {
          let mask = @ui_dsl.overlay(
            position=@ui_protocol.PositionMode::Fixed,
            left=0.0,
            right=0.0,
            top=0.0,
            bottom=0.0,
            z_index=599,
            style=@ui_dsl.Style::of([
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_backdrop }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            test_id?=mask_tid,
            children=[],
          )
          if mask_closable || close_on_esc {
            let mask_hid = @ui_protocol.register_handler(fn(ev) {
              match ev {
                @ui_protocol.EventFrame::Pointer(
                  kind=@ui_protocol.EventKind::Click,
                  ..
                ) if mask_closable => close()
                @ui_protocol.EventFrame::Key(
                  kind=@ui_protocol.EventKind::KeyDown,
                  key_code~,
                  ..
                ) if close_on_esc && key_code == @ui_protocol.KEY_ESCAPE =>
                  close()
                _ => ()
              }
            })
            if mask_closable {
              @ui_protocol.emit_bind_event(
                mask.id(),
                @ui_protocol.EventKind::Click,
                mask_hid,
              )
            }
            if close_on_esc {
              @ui_protocol.emit_bind_event(
                mask.id(),
                @ui_protocol.EventKind::KeyDown,
                mask_hid,
              )
            }
            @ui_reactive.on_cleanup(fn() {
              @ui_protocol.unregister_handler(mask_hid)
            })
          }
          @ui_dsl.animate_enter(
            mask,
            from_opacity=0.0,
            from_tx=0.0,
            from_ty=0.0,
            transition=@ui_protocol.Transition::Tween(
              duration_ms=200.0,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          mask
        },
      ),
    )
  }
  layers.push(
    @ui_dsl.show(
      fn() { open.get() },
      exit_transition=@ui_protocol.Transition::Tween(
        duration_ms=200.0,
        easing=@ui_protocol.Easing::EaseInOut,
      ),
      exit_opacity=0.0,
      exit_tx=dir_tx,
      exit_ty=dir_ty,
      fn() {
        let t0 = @ui_dsl.use_theme_peek()
        let title_node = @ui_dsl.text(
          title,
          size=16.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=t0.text_primary,
          animate=@ui_dsl.theme_transition(),
        )
        @ui_dsl.bind_text_style(title_node, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 16.0,
            weight: @ui_protocol.FontWeight::SemiBold,
            color: t.text_primary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let header_row = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.gap(12.0),
          ]),
          children=[
            title_node,
            desktop_close_icon_button(
              label="Close",
              test_id?=close_tid,
              on_press=close,
            ),
          ],
        )
        let hairline = @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(1.0),
          style=@ui_dsl.Style::of([
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[],
        )
        let panel_children : Array[@ui_dsl.Node] = [
          header_row,
          hairline,
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            flex_grow=1.0,
            gap=10.0,
            children=children(),
          ),
        ]
        let panel_style = @ui_dsl.Style::of([
          @ui_dsl.pad(20.0),
          @ui_dsl.gap(14.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=12.0,
              blur=28.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.34),
            ),
          ),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ])
        let panel = match side {
          Left =>
            @ui_dsl.overlay(
              position=@ui_protocol.PositionMode::Fixed,
              left=0.0,
              top=0.0,
              bottom=0.0,
              width=@ui_protocol.Size::Px(size),
              z_index=600,
              style=panel_style,
              test_id?,
              children=panel_children,
            )
          Right =>
            @ui_dsl.overlay(
              position=@ui_protocol.PositionMode::Fixed,
              right=0.0,
              top=0.0,
              bottom=0.0,
              width=@ui_protocol.Size::Px(size),
              z_index=600,
              style=panel_style,
              test_id?,
              children=panel_children,
            )
          Top =>
            @ui_dsl.overlay(
              position=@ui_protocol.PositionMode::Fixed,
              left=0.0,
              right=0.0,
              top=0.0,
              height=@ui_protocol.Size::Px(size),
              z_index=600,
              style=panel_style,
              test_id?,
              children=panel_children,
            )
          Bottom =>
            @ui_dsl.overlay(
              position=@ui_protocol.PositionMode::Fixed,
              left=0.0,
              right=0.0,
              bottom=0.0,
              height=@ui_protocol.Size::Px(size),
              z_index=600,
              style=panel_style,
              test_id?,
              children=panel_children,
            )
        }
        @ui_protocol.emit_set_semantics(panel.id(), {
          role: Some(@ui_protocol.A11yRole::Dialog),
          label: Some(title),
          value: None,
          description: None,
          state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
        })
        if close_on_esc {
          let key_hid = @ui_protocol.register_handler(fn(ev) {
            match ev {
              @ui_protocol.EventFrame::Key(
                kind=@ui_protocol.EventKind::KeyDown,
                key_code~,
                ..
              ) if key_code == @ui_protocol.KEY_ESCAPE => close()
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            panel.id(),
            @ui_protocol.EventKind::KeyDown,
            key_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(key_hid)
          })
        }
        @ui_protocol.request_focus(panel.id())
        @ui_dsl.on_mounted(fn() {
          if open.peek() {
            @ui_protocol.request_focus(panel.id())
          }
        })
        @ui_dsl.animate_enter(
          panel,
          from_opacity=0.0,
          from_tx=dir_tx,
          from_ty=dir_ty,
          transition=@ui_protocol.Transition::spring_duration(
            duration_s=0.26,
            bounce=0.0,
          ),
        )
        panel
      },
    ),
  )
  @ui_dsl.group(children=layers)
}

///|
pub(all) struct CommandItem {
  id : String
  label : String
  shortcut : String
  group : String
  on_run : () -> Unit
}

///|
pub fn CommandItem::new(
  id~ : String,
  label~ : String,
  shortcut~ : String = "",
  group~ : String = "",
  on_run : () -> Unit,
) -> CommandItem {
  { id, label, shortcut, group, on_run, }
}

///|
/// Reusable Command Palette with case-insensitive filtering and shortcut badges.
pub fn command_palette(
  open : @ui_reactive.Signal[Bool],
  items : Array[CommandItem],
  placeholder~ : String = "Type a command...",
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let query = @ui_reactive.use_signal("")
  let filter_items = fn() -> Array[CommandItem] {
    let q = query.get().to_lower()
    if q.length() == 0 {
      return items
    }
    let out : Array[CommandItem] = []
    for item in items {
      if item.label.to_lower().contains(q) || item.group.to_lower().contains(q) {
        out.push(item)
      }
    }
    out
  }
  modal(
    open,
    title="Command Palette",
    width=520.0,
    test_id?,
    on_close=fn() {
      query.set("")
      on_close()
    },
    children=fn() {
      [
        text_input(
          query,
          placeholder~,
          test_id=match test_id {
            Some(tid) => "\{tid}-search"
            None => "command-palette-search"
          },
        ),
        @ui_dsl.for_each(
          filter_items,
          key=fn(item) { item.id },
          fn(item) {
            let row_node = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(10.0, 8.0),
                @ui_dsl.radius(6.0),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              ]),
              test_id="cmd-item-\{item.id}",
              children=[
                @ui_dsl.text(item.label, size=14.0),
                @ui_dsl.show(fn() { item.shortcut.length() > 0 }, fn() {
                  badge(item.shortcut, variant=BadgeVariant::Neutral)
                }),
              ],
            )
            @ui_base.headless_button(row_node, item.label, on_press=fn() {
              open.set(false)
              query.set("")
              (item.on_run)()
            })
          },
          gap=4.0,
        ),
      ]
    },
  )
}

///|
/// Hover tooltip wrapping a trigger node with viewport-aware `Fixed` placement,
/// ancestor-diffed `PointerEnter`/`PointerLeave`, and `pointer_events_none` overlay.
pub fn tooltip(
  text : String,
  trigger : @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let visible = @ui_reactive.use_signal(false)
  let wrapper = @ui_dsl.column(test_id?, children=[trigger])
  let enter_hid = @ui_protocol.register_handler(fn(_ev) { visible.set(true) })
  let leave_hid = @ui_protocol.register_handler(fn(_ev) { visible.set(false) })
  @ui_protocol.emit_bind_event(
    wrapper.id,
    @ui_protocol.EventKind::PointerEnter,
    enter_hid,
  )
  @ui_protocol.emit_bind_event(
    wrapper.id,
    @ui_protocol.EventKind::PointerLeave,
    leave_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(enter_hid)
    @ui_protocol.unregister_handler(leave_hid)
    @ui_protocol.emit_bind_event(
      wrapper.id,
      @ui_protocol.EventKind::PointerEnter,
      @ui_protocol.HandlerId::new(0U),
    )
    @ui_protocol.emit_bind_event(
      wrapper.id,
      @ui_protocol.EventKind::PointerLeave,
      @ui_protocol.HandlerId::new(0U),
    )
  })
  let rect_sig = @ui_dsl.use_node_rect(wrapper)
  let mut char_units : Double = 0.0
  for ch in text {
    if ch.to_int() > 127 {
      char_units += 13.0
    } else {
      char_units += 7.5
    }
  }
  let raw_w = Float::from_double(char_units) + (24.0 : Float)
  let est_w : Float = if raw_w > (268.0 : Float) {
    (268.0 : Float)
  } else if raw_w < (72.0 : Float) {
    (72.0 : Float)
  } else {
    raw_w
  }
  let est_lines = (Float::from_double(char_units) / (244.0 : Float)).to_int() +
    1
  let est_h : Float = Float::from_int(est_lines) * (18.0 : Float) +
    (14.0 : Float)
  let tip_tid = match test_id {
    Some(tid) => Some("\{tid}-content")
    None => None
  }
  let tip_host = @ui_dsl.show(
    fn() { visible.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=120.0,
      easing=@ui_protocol.Easing::EaseOut,
    ),
    exit_opacity=0.0,
    exit_ty=4.0,
    fn() {
      let t0 = @ui_dsl.use_theme_peek()
      let tip_text = @ui_dsl.text(
        text,
        size=12.5,
        weight=@ui_protocol.FontWeight::Medium,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(tip_text, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 12.5,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let tip = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        z_index=800,
        style=@ui_dsl.Style::of([
          @ui_dsl.max_width(@ui_protocol.Size::Px(280.0)),
          @ui_dsl.pad_xy(10.0, 6.0),
          @ui_dsl.pointer_events_none(),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=8.0,
              blur=22.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.30),
            ),
          ),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?=tip_tid,
        children=[tip_text],
      )
      let tip_rect_sig = @ui_dsl.use_node_rect(tip)
      @ui_dsl.bind_layout_style(tip, fn() {
        let r = rect_sig.get()
        let tr = tip_rect_sig.get()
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
        let tip_w = if tr.width > (1.0 : Float) { tr.width } else { est_w }
        let tip_h = if tr.height > (1.0 : Float) { tr.height } else { est_h }
        let mut left_px = r.x + r.width * (0.5 : Float) - tip_w * (0.5 : Float)
        let max_left = vp_w - tip_w - (8.0 : Float)
        if left_px > max_left {
          left_px = max_left
        }
        if left_px < (8.0 : Float) {
          left_px = (8.0 : Float)
        }
        let mut top_px = if r.y < tip_h + (12.0 : Float) {
          r.y + r.height + (8.0 : Float)
        } else {
          r.y - tip_h - (8.0 : Float)
        }
        let max_top = vp_h - tip_h - (8.0 : Float)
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
      @ui_dsl.animate_enter(
        tip,
        from_opacity=0.0,
        from_ty=4.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=140.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      tip
    },
  )
  @ui_dsl.group(children=[wrapper, tip_host])
}

///|
pub(all) struct MenuActionItem {
  id : String
  label : String
  shortcut : String
  disabled : Bool
  destructive : Bool
  on_select : () -> Unit
}

///|
pub fn MenuActionItem::new(
  id~ : String,
  label~ : String,
  shortcut~ : String = "",
  disabled~ : Bool = false,
  destructive~ : Bool = false,
  on_select : () -> Unit,
) -> MenuActionItem {
  { id, label, shortcut, disabled, destructive, on_select, }
}

///|
/// Dropdown menu with shortcut badges and keyboard dismissal.
pub fn dropdown_menu(
  trigger_label : String,
  items : Array[MenuActionItem],
  open? : @ui_reactive.Signal[Bool],
  test_id? : String,
) -> @ui_dsl.Node {
  let open_sig = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let base_items : Array[@ui_base.HeadlessMenuItem] = []
  for item in items {
    base_items.push({ id: item.id, label: item.label, disabled: item.disabled, })
  }
  let clean_label = if trigger_label.has_suffix(" v") ||
    trigger_label.has_suffix(" ▾") {
    trigger_label[0:trigger_label.length() - 2].to_owned()
  } else {
    trigger_label
  }
  let t0 = @ui_dsl.use_theme_peek()
  let label_node = @ui_dsl.text(
    clean_label,
    size=13.5,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_primary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(label_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.5,
      weight: @ui_protocol.FontWeight::Medium,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let chevron_node = @ui_dsl.text(
    "▾",
    size=12.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(chevron_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let trigger_tid = match test_id {
    Some(tid) => "\{tid}-trigger"
    None => "dropdown-trigger"
  }
  let trigger_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.gap(8.0),
      @ui_dsl.pad_xy(12.0, 7.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id=trigger_tid,
    children=[label_node, chevron_node],
  )
  let trigger = @ui_base.headless_button(trigger_row, clean_label, on_press=fn() {
    open_sig.update(fn(v) { !v })
  })
  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let menu_tid = match test_id {
    Some(tid) => Some("\{tid}-menu")
    None => None
  }
  let backdrop_layer = @ui_dsl.show(fn() { open_sig.get() }, fn() {
    let backdrop = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=719,
      test_id?=backdrop_tid,
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open_sig.set(false)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => open_sig.set(false)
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
  let menu_layer = @ui_base.headless_menu(
    open_sig,
    base_items,
    label=clean_label,
    on_select=fn(chosen_id) {
      for item in items {
        if item.id == chosen_id && !item.disabled {
          (item.on_select)()
        }
      }
    },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.94,
    exit_sy=0.94,
    exit_ty=-4.0,
    render_item=fn(mi, highlighted) {
      desktop_menu_item_row(mi, items, highlighted, "menu-item-\{mi.id}")
    },
    render_container=fn(menu_children) {
      let menu_card = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        top=38.0,
        left=0.0,
        z_index=720,
        style=@ui_dsl.Style::of([
          @ui_dsl.min_width(@ui_protocol.Size::Px(176.0)),
          @ui_dsl.pad(4.0),
          @ui_dsl.gap(2.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=8.0,
              blur=20.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.28),
            ),
          ),
          @ui_dsl.clip_overflow(),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?=menu_tid,
        children=menu_children,
      )
      let card_hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => open_sig.set(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        menu_card.id(),
        @ui_protocol.EventKind::Click,
        card_hid,
      )
      @ui_protocol.emit_bind_event(
        menu_card.id(),
        @ui_protocol.EventKind::KeyDown,
        card_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(card_hid) })
      animate_enter_zoom(
        menu_card,
        from_opacity=0.0,
        from_sx=0.94,
        from_sy=0.94,
        from_ty=-4.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=150.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      menu_card
    },
  )
  @ui_dsl.column(
    position=@ui_protocol.PositionMode::Relative,
    align=@ui_protocol.Align::Start,
    test_id?,
    children=[trigger, backdrop_layer, menu_layer],
  )
}

///|
/// Right-click / programmatic context menu surface with bounded width, viewport clamping,
/// transparent click-outside backdrop, and `Escape` dismissal.
pub fn context_menu(
  open : @ui_reactive.Signal[Bool],
  items : Array[MenuActionItem],
  anchor_x~ : Float = 0.0,
  anchor_y~ : Float = 0.0,
  anchor_x_sig? : @ui_reactive.Signal[Float],
  anchor_y_sig? : @ui_reactive.Signal[Float],
  width~ : Float = 204.0,
  test_id? : String,
  on_select~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let base_items : Array[@ui_base.HeadlessMenuItem] = []
  for item in items {
    base_items.push({ id: item.id, label: item.label, disabled: item.disabled, })
  }
  let clamped_width : Float = if width < (168.0 : Float) {
    (168.0 : Float)
  } else if width > (260.0 : Float) {
    (260.0 : Float)
  } else {
    width
  }
  let resolve_pos = fn() -> (Float, Float) {
    let raw_x = match anchor_x_sig {
      Some(s) => s.get()
      None => anchor_x
    }
    let raw_y = match anchor_y_sig {
      Some(s) => s.get()
      None => anchor_y
    }
    let (vp_w_raw, vp_h_raw) = @ui_protocol.viewport_size()
    let vp_w = if vp_w_raw > (0.0 : Float) {
      vp_w_raw
    } else {
      (1280.0 : Float)
    }
    let vp_h = if vp_h_raw > (0.0 : Float) { vp_h_raw } else { (720.0 : Float) }
    let est_h : Float = Float::from_int(items.length()) * (34.0 : Float) +
      (16.0 : Float)
    let mut cx = raw_x
    let mut cy = raw_y
    let max_x = vp_w - clamped_width - (8.0 : Float)
    let max_y = vp_h - est_h - (8.0 : Float)
    if cx > max_x {
      cx = max_x
    }
    if cx < (8.0 : Float) {
      cx = (8.0 : Float)
    }
    if cy > max_y {
      cy = max_y
    }
    if cy < (8.0 : Float) {
      cy = (8.0 : Float)
    }
    (cx, cy)
  }
  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let backdrop = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=749,
      test_id?=backdrop_tid,
      children=[],
    )
    let close_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          button~,
          ..
        ) if button != b'\x00' => open.set(false)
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
      @ui_protocol.EventKind::PointerDown,
      close_hid,
    )
    @ui_protocol.emit_bind_event(
      backdrop.id(),
      @ui_protocol.EventKind::Click,
      close_hid,
    )
    @ui_protocol.emit_bind_event(
      backdrop.id(),
      @ui_protocol.EventKind::KeyDown,
      close_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(close_hid) })
    backdrop
  })
  let menu_layer = @ui_base.headless_menu(
    open,
    base_items,
    label="Context Menu",
    on_select=fn(chosen_id) {
      for item in items {
        if item.id == chosen_id && !item.disabled {
          (item.on_select)()
        }
      }
      on_select(chosen_id)
    },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.92,
    exit_sy=0.92,
    exit_ty=-4.0,
    render_item=fn(mi, highlighted) {
      desktop_menu_item_row(mi, items, highlighted, "ctx-item-\{mi.id}")
    },
    render_container=fn(menu_children) {
      let menu_card = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=750,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(clamped_width),
          @ui_dsl.min_width(@ui_protocol.Size::Px(168.0)),
          @ui_dsl.max_width(@ui_protocol.Size::Px(260.0)),
          @ui_dsl.pad(4.0),
          @ui_dsl.gap(2.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=10.0,
              blur=24.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.32),
            ),
          ),
          @ui_dsl.clip_overflow(),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?,
        children=menu_children,
      )
      @ui_dsl.bind_layout_style(menu_card, fn() {
        let (cx, cy) = resolve_pos()
        { ..@ui_protocol.LayoutStyle::empty(), left: Some(cx), top: Some(cy), }
      })
      let card_hid = @ui_protocol.register_handler(fn(ev) {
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
        menu_card.id(),
        @ui_protocol.EventKind::Click,
        card_hid,
      )
      @ui_protocol.emit_bind_event(
        menu_card.id(),
        @ui_protocol.EventKind::KeyDown,
        card_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(card_hid) })
      @ui_dsl.on_mounted(fn() { @ui_protocol.request_focus(menu_card.id()) })
      animate_enter_zoom(
        menu_card,
        from_opacity=0.0,
        from_sx=0.92,
        from_sy=0.92,
        from_ty=-4.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=150.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      menu_card
    },
  )
  @ui_dsl.group(children=[backdrop_layer, menu_layer])
}

///|
/// Interactive right-click trigger area that opens a `context_menu` at the pointer's
/// screen coordinates (`button == b'\x02'`) with automatic viewport clamping.
pub fn context_menu_area(
  trigger : @ui_dsl.Node,
  items : Array[MenuActionItem],
  open? : @ui_reactive.Signal[Bool],
  width~ : Float = 204.0,
  test_id? : String,
  on_select~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let open_sig = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let anchor_x = @ui_reactive.use_signal((0.0 : Float))
  let anchor_y = @ui_reactive.use_signal((0.0 : Float))
  let wrapper = @ui_dsl.column(test_id?, children=[trigger])
  let rclick_hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x~,
        y~,
        button~,
        ..
      ) if button == b'\x02' => {
        anchor_x.set(x)
        anchor_y.set(y)
        open_sig.set(true)
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    wrapper.id(),
    @ui_protocol.EventKind::PointerDown,
    rclick_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(rclick_hid)
    @ui_protocol.emit_bind_event(
      wrapper.id(),
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.HandlerId::new(0U),
    )
  })
  let menu_tid = match test_id {
    Some(tid) => Some("\{tid}-menu")
    None => None
  }
  @ui_dsl.group(children=[
    wrapper,
    context_menu(
      open_sig,
      items,
      anchor_x_sig=anchor_x,
      anchor_y_sig=anchor_y,
      width~,
      test_id?=menu_tid,
      on_select~,
    ),
  ])
}

///|
/// Confirmation AlertDialog with cancel & confirm actions.
pub fn alert_dialog(
  open : @ui_reactive.Signal[Bool],
  title~ : String,
  description~ : String,
  confirm_label~ : String = "Confirm",
  cancel_label~ : String = "Cancel",
  destructive~ : Bool = false,
  test_id? : String,
  on_confirm~ : () -> Unit,
  on_cancel~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let close = fn() {
    open.set(false)
    on_cancel()
  }
  let close_tid = match test_id {
    Some(tid) => Some("\{tid}-close")
    None => None
  }
  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let cancel_tid = match test_id {
    Some(tid) => "\{tid}-cancel"
    None => "alert-cancel"
  }
  let confirm_tid = match test_id {
    Some(tid) => "\{tid}-confirm"
    None => "alert-confirm"
  }
  let backdrop_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=160.0,
      easing=@ui_protocol.Easing::EaseOut,
    ),
    exit_opacity=0.0,
    fn() {
      let backdrop = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        z_index=649,
        style=@ui_dsl.Style::of([
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_backdrop }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?=backdrop_tid,
        children=[],
      )
      let backdrop_handler = @ui_protocol.register_handler(fn(evt) {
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
        backdrop.id(),
        @ui_protocol.EventKind::Click,
        backdrop_handler,
      )
      @ui_protocol.emit_bind_event(
        backdrop.id(),
        @ui_protocol.EventKind::KeyDown,
        backdrop_handler,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(backdrop_handler)
      })
      @ui_dsl.animate_enter(
        backdrop,
        from_opacity=0.0,
        from_tx=0.0,
        from_ty=0.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=180.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      backdrop
    },
  )
  let dialog_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=150.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.92,
    exit_sy=0.92,
    exit_ty=8.0,
    fn() {
      let t0 = @ui_dsl.use_theme_peek()
      let title_node = @ui_dsl.text(
        title,
        size=16.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(title_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 16.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let desc_node = @ui_dsl.text(
        description,
        size=14.0,
        color=t0.text_secondary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(desc_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 14.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_secondary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let header_row = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
          @ui_dsl.gap(12.0),
        ]),
        children=[
          title_node,
          desktop_close_icon_button(
            label="Close",
            test_id?=close_tid,
            on_press=close,
          ),
        ],
      )
      let hairline = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(1.0),
        style=@ui_dsl.Style::of([
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        children=[],
      )
      let action_row = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(8.0),
          @ui_dsl.justify(@ui_protocol.Justify::End),
          @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=4.0)),
        ]),
        children=[
          button(
            cancel_label,
            variant=ButtonVariant::Secondary,
            test_id=cancel_tid,
            on_click=close,
          ),
          button(
            confirm_label,
            variant=if destructive {
              ButtonVariant::Danger
            } else {
              ButtonVariant::Primary
            },
            destructive~,
            test_id=confirm_tid,
            on_click=fn() {
              open.set(false)
              on_confirm()
            },
          ),
        ],
      )
      let dialog_card = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(420.0),
          @ui_dsl.pad(20.0),
          @ui_dsl.gap(14.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_lg }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=12.0,
              blur=28.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.36),
            ),
          ),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?,
        children=[header_row, hairline, desc_node, action_row],
      )
      @ui_protocol.emit_set_semantics(dialog_card.id(), {
        role: Some(@ui_protocol.A11yRole::Dialog),
        label: Some(title),
        value: None,
        description: Some(description),
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      let card_handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => close()
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        dialog_card.id(),
        @ui_protocol.EventKind::Click,
        card_handler,
      )
      @ui_protocol.emit_bind_event(
        dialog_card.id(),
        @ui_protocol.EventKind::KeyDown,
        card_handler,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(card_handler)
      })
      @ui_protocol.request_focus(dialog_card.id())
      @ui_dsl.on_mounted(fn() {
        if open.peek() {
          @ui_protocol.request_focus(dialog_card.id())
        }
      })
      let dialog_stage = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        z_index=650,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        children=[dialog_card],
      )
      animate_enter_zoom(
        dialog_stage,
        from_opacity=0.0,
        from_sx=0.92,
        from_sy=0.92,
        from_ty=10.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.24,
          bounce=0.05,
        ),
      )
      dialog_stage
    },
  )
  @ui_dsl.group(children=[backdrop_layer, dialog_layer])
}

///|
/// Floating confirmation popover anchored to a trigger button (`PositionMode::Fixed`,
/// zero layout shift, click-outside backdrop, and Naive UI symmetric zoom + fade enter/exit).
pub fn popconfirm(
  trigger_label : String,
  message : String,
  confirm_label~ : String = "Confirm",
  cancel_label~ : String = "Cancel",
  test_id? : String,
  on_confirm~ : () -> Unit,
) -> @ui_dsl.Node {
  let open = @ui_reactive.use_signal(false)
  let close = fn() { open.set(false) }
  let trigger_tid = match test_id {
    Some(tid) => Some("\{tid}-trigger")
    None => None
  }
  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let card_tid = match test_id {
    Some(tid) => Some("\{tid}-card")
    None => None
  }
  let cancel_tid = match test_id {
    Some(tid) => Some("\{tid}-cancel")
    None => None
  }
  let confirm_tid = match test_id {
    Some(tid) => Some("\{tid}-confirm")
    None => None
  }
  let trigger = button(
    trigger_label,
    variant=ButtonVariant::Danger,
    test_id?=trigger_tid,
    on_click=fn() { open.update(fn(v) { !v }) },
  )
  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(trigger_label),
      value: None,
      description: Some(message),
      state_bits: Some(bits),
    })
  })
  let wrapper = @ui_dsl.column(test_id?, children=[trigger])
  let rect_sig = @ui_dsl.use_node_rect(wrapper)
  let est_w : Float = 248.0
  let est_h : Float = 92.0
  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let backdrop = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=719,
      test_id?=backdrop_tid,
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          close()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => close()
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
    exit_sx=0.85,
    exit_sy=0.85,
    exit_ty=4.0,
    fn() {
      let t0 = @ui_dsl.use_theme_peek()
      let msg_node = @ui_dsl.text(
        message,
        size=13.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(msg_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let card = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=720,
        style=@ui_dsl.Style::of([
          @ui_dsl.min_width(@ui_protocol.Size::Px(220.0)),
          @ui_dsl.max_width(@ui_protocol.Size::Px(300.0)),
          @ui_dsl.pad(14.0),
          @ui_dsl.gap(12.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=10.0,
              blur=24.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.32),
            ),
          ),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?=card_tid,
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            align=@ui_protocol.Align::Center,
            children=[
              toast_icon_badge(
                ToastVariant::Warning,
                size_px=18.0,
                glyph_size=11.0,
              ),
              @ui_dsl.column(
                flex_grow=1.0,
                min_width=@ui_protocol.Size::Px(0.0),
                children=[msg_node],
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            justify=@ui_protocol.Justify::End,
            children=[
              button(
                cancel_label,
                variant=ButtonVariant::Secondary,
                test_id?=cancel_tid,
                on_click=close,
              ),
              button(
                confirm_label,
                variant=ButtonVariant::Danger,
                test_id?=confirm_tid,
                on_click=fn() {
                  close()
                  on_confirm()
                },
              ),
            ],
          ),
        ],
      )
      let card_rect_sig = @ui_dsl.use_node_rect(card)
      @ui_dsl.bind_layout_style(card, fn() {
        let r = rect_sig.get()
        let cr = card_rect_sig.get()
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
        let card_w = if cr.width > (1.0 : Float) { cr.width } else { est_w }
        let card_h = if cr.height > (1.0 : Float) { cr.height } else { est_h }
        let mut left_px = r.x + r.width * (0.5 : Float) - card_w * (0.5 : Float)
        let max_left = vp_w - card_w - (8.0 : Float)
        if left_px > max_left {
          left_px = max_left
        }
        if left_px < (8.0 : Float) {
          left_px = (8.0 : Float)
        }
        let above_top = r.y - card_h - (8.0 : Float)
        let below_top = r.y + r.height + (8.0 : Float)
        let mut top_px = if above_top < (8.0 : Float) {
          below_top
        } else {
          above_top
        }
        let max_top = vp_h - card_h - (8.0 : Float)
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
      let card_hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => close()
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        card.id(),
        @ui_protocol.EventKind::Click,
        card_hid,
      )
      @ui_protocol.emit_bind_event(
        card.id(),
        @ui_protocol.EventKind::KeyDown,
        card_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(card_hid) })
      @ui_dsl.on_mounted(fn() { @ui_protocol.request_focus(card.id()) })
      animate_enter_zoom(
        card,
        from_opacity=0.0,
        from_sx=0.85,
        from_sy=0.85,
        from_ty=4.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=150.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      card
    },
  )
  @ui_dsl.group(children=[wrapper, backdrop_layer, popup_layer])
}

///|
/// Searchable Combobox / Autocomplete input.
pub fn combobox(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  placeholder~ : String = "Search...",
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let filter = @ui_reactive.use_signal("")
  let filtered = @ui_reactive.use_memo(fn() {
    let q = filter.get().to_lower()
    if q.length() == 0 {
      return options
    }
    let out : Array[(String, String)] = []
    for pair in options {
      if pair.1.to_lower().contains(q) || pair.0.to_lower().contains(q) {
        out.push(pair)
      }
    }
    out
  })
  @ui_dsl.column(gap=6.0, test_id?, children=[
    text_input(
      filter,
      placeholder~,
      test_id=match test_id {
        Some(tid) => "\{tid}-input"
        None => "combobox-input"
      },
    ),
    @ui_dsl.for_each(
      fn() { filtered.get() },
      key=fn(p) { p.0 },
      fn(pair) {
        let is_sel = @ui_reactive.use_memo(fn() { selected.get() == pair.0 })
        let item_node = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(8.0, 5.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              if is_sel.get() {
                t.accent_primary
              } else {
                t.bg_surface_secondary
              }
            }),
          ]),
          test_id="combobox-opt-\{pair.0}",
          children=[@ui_dsl.text(pair.1, size=13.0)],
        )
        @ui_base.headless_button(item_node, pair.1, on_press=fn() {
          selected.set(pair.0)
          on_change(pair.0)
        })
      },
      gap=4.0,
    ),
  ])
}

///|
/// Multi-tag input supporting adding and removing string tags.
pub fn tag_input(
  tags : @ui_reactive.Signal[Array[String]],
  placeholder~ : String = "Add tag...",
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let draft = @ui_reactive.use_signal("")
  let add_tag = fn(raw : String) {
    let trimmed = raw.trim().to_owned()
    if trimmed.length() == 0 {
      return
    }
    let cur = tags.peek()
    for t in cur {
      if t == trimmed {
        draft.set("")
        return
      }
    }
    let next = cur.copy()
    next.push(trimmed)
    tags.set(next)
    draft.set("")
    on_change(next)
  }
  @ui_dsl.column(gap=8.0, test_id?, children=[
    @ui_dsl.for_each(
      fn() { tags.get() },
      key=fn(t) { t },
      fn(tag) {
        let t0 = @ui_dsl.use_theme_peek()
        let label_node = @ui_dsl.text(
          tag,
          size=12.5,
          weight=@ui_protocol.FontWeight::Medium,
          color=t0.text_primary,
          animate=@ui_dsl.theme_transition(),
        )
        @ui_dsl.bind_text_style(label_node, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.5,
            weight: @ui_protocol.FontWeight::Medium,
            color: t.text_primary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let close_btn = desktop_close_icon_button(
          label="Remove \{tag}",
          size_px=18.0,
          glyph_size=12.0,
          radius_px=999.0,
          test_id="tag-remove-\{tag}",
          on_press=fn() {
            let next : Array[String] = []
            for item in tags.peek() {
              if item != tag {
                next.push(item)
              }
            }
            tags.set(next)
            on_change(next)
          },
        )
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_edge(
              @ui_protocol.Edge::only(top=3.0, bottom=3.0, left=9.0, right=5.0),
            ),
            @ui_dsl.gap(6.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.radius(6.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
            }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="tag-\{tag}",
          children=[label_node, close_btn],
        )
      },
      direction=@ui_protocol.Direction::Row,
      gap=6.0,
    ),
    text_input(
      draft,
      placeholder~,
      test_id=match test_id {
        Some(tid) => "\{tid}-input"
        None => "tag-input-field"
      },
      on_submit=add_tag,
    ),
  ])
}

///|
/// Numeric stepper input with min/max clamping.
pub fn number_input(
  value : @ui_reactive.Signal[Double],
  min~ : Double = -1000000.0,
  max~ : Double = 1000000.0,
  step~ : Double = 1.0,
  test_id? : String,
  on_change~ : (Double) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let set_clamped = fn(next : Double) {
    let clamped = if next < min { min } else if next > max { max } else { next }
    value.set(clamped)
    on_change(clamped)
  }
  let base_id = match test_id {
    Some(tid) => tid
    None => "number-input"
  }
  let t0 = @ui_dsl.use_theme_peek()
  let make_step_btn = fn(
    glyph_str : String,
    a11y_label : String,
    tid : String,
    on_press : () -> Unit,
  ) -> @ui_dsl.Node {
    let glyph = @ui_dsl.text(
      glyph_str,
      size=14.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_secondary,
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(glyph, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 14.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let btn_box = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(28.0),
        @ui_dsl.h(32.0),
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      test_id=tid,
      children=[glyph],
    )
    @ui_base.headless_button(btn_box, a11y_label, on_press~)
  }
  let make_divider = fn() -> @ui_dsl.Node {
    @ui_dsl.row(
      width=@ui_protocol.Size::Px(1.0),
      height=@ui_protocol.Size::Fill,
      flex_shrink=0.0,
      style=@ui_dsl.Style::of([
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      children=[],
    )
  }
  let val_text = @ui_dsl.text_dyn(
    fn() { "\{value.get()}" },
    size=13.5,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_primary,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(val_text, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.5,
      weight: @ui_protocol.FontWeight::Medium,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let val_box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.min_width(@ui_protocol.Size::Px(48.0)),
      @ui_dsl.h_fill(),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    children=[val_text],
  )
  let dec_btn = make_step_btn("−", "Decrease", "\{base_id}-dec", fn() {
    set_clamped(value.peek() - step)
  })
  let inc_btn = make_step_btn("+", "Increase", "\{base_id}-inc", fn() {
    set_clamped(value.peek() + step)
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.height(@ui_protocol.Size::Px(34.0)),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.clip_overflow(),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?,
    children=[dec_btn, make_divider(), val_box, make_divider(), inc_btn],
  )
}

///|
/// Compact desktop segmented control.
pub fn segmented_control(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let init_selected = selected.peek()
  let children : Array[@ui_dsl.Node] = []
  for pair in options {
    let id = pair.0
    let label = pair.1
    let is_active = @ui_reactive.use_memo(fn() { selected.get() == id })
    let init_active = init_selected == id
    let label_node = @ui_dsl.text(
      label,
      size=13.0,
      weight=if init_active {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      },
      color=if init_active { t0.text_on_accent } else { t0.text_secondary },
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_protocol.Transition::snappy(),
    )
    @ui_dsl.bind_text_style(label_node, fn() {
      let t = @ui_dsl.use_theme()
      let active = is_active.get()
      {
        font_size: 13.0,
        weight: if active {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Medium
        },
        color: if active {
          t.text_on_accent
        } else {
          t.text_secondary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let seg = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(12.0, 5.0),
        @ui_dsl.radius(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_active.get() {
            t.accent_primary
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          }
        }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id="seg-\{id}",
      children=[label_node],
    )
    let btn = @ui_base.headless_button(seg, label, on_press=fn() {
      selected.set(id)
      on_change(id)
    })
    let _ = @ui_reactive.use_effect(fn() {
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if is_active.get() {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(btn.id(), {
        role: Some(@ui_protocol.A11yRole::Button),
        label: Some(label),
        value: Some(id),
        description: None,
        state_bits: Some(bits),
      })
    })
    children.push(btn)
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad(3.0),
      @ui_dsl.gap(3.0),
      @ui_dsl.radius(8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?,
    children~,
  )
}

///|
/// Hierarchical breadcrumb bar.
pub fn breadcrumb(
  items : Array[(String, () -> Unit)],
  separator~ : String = "/",
  test_id? : String,
) -> @ui_dsl.Node {
  let nodes : Array[@ui_dsl.Node] = []
  for i in 0..<items.length() {
    if i > 0 {
      nodes.push(
        @ui_dsl.text(
          separator,
          size=12.0,
          color=@ui_dsl.use_theme_peek().text_secondary,
        ),
      )
    }
    let item = items[i]
    let btn = @ui_dsl.text(item.0, size=13.0)
    nodes.push(@ui_base.headless_button(btn, item.0, on_press=item.1))
  }
  @ui_dsl.row(
    gap=6.0,
    align=@ui_protocol.Align::Center,
    test_id?,
    children=nodes,
  )
}

///|
/// Page navigator with previous/next controls and page bounds clamping.
pub fn pagination(
  page : @ui_reactive.Signal[Int32],
  total_pages : Int32,
  test_id? : String,
  on_change~ : (Int32) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let max_p = if total_pages < 1 { 1 } else { total_pages }
  let base_id = match test_id {
    Some(tid) => tid
    None => "pagination"
  }
  let t0 = @ui_dsl.use_theme_peek()
  let make_nav_btn = fn(
    text_label : String,
    a11y_label : String,
    tid : String,
    is_disabled : () -> Bool,
    on_press : () -> Unit,
  ) -> @ui_dsl.Node {
    let lbl = @ui_dsl.text(
      text_label,
      size=13.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_primary,
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 13.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let box = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.height(@ui_protocol.Size::Px(30.0)),
        @ui_dsl.pad_xy(10.0, 4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
        @ui_dsl.opacity_dyn(fn() {
          if is_disabled() {
            (0.45 : Float)
          } else {
            (1.0 : Float)
          }
        }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      test_id=tid,
      children=[lbl],
    )
    @ui_base.headless_button(box, a11y_label, on_press~)
  }
  let prev_btn = make_nav_btn(
    "‹ Prev",
    "Prev",
    "\{base_id}-prev",
    fn() { page.get() <= 1 },
    fn() {
      let cur = page.peek()
      if cur > 1 {
        page.set(cur - 1)
        on_change(cur - 1)
      }
    },
  )
  let next_btn = make_nav_btn(
    "Next ›",
    "Next",
    "\{base_id}-next",
    fn() { page.get() >= max_p },
    fn() {
      let cur = page.peek()
      if cur < max_p {
        page.set(cur + 1)
        on_change(cur + 1)
      }
    },
  )
  let indicator_text = @ui_dsl.text_dyn(
    fn() { "\{page.get()} / \{max_p}" },
    size=13.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_primary,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(indicator_text, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let indicator_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.height(@ui_protocol.Size::Px(30.0)),
      @ui_dsl.pad_xy(10.0, 4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[indicator_text],
  )
  @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, test_id?, children=[
    prev_btn, indicator_pill, next_btn,
  ])
}

///|
/// Skeleton loading placeholder block.
pub fn skeleton(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(160.0),
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(16.0),
  radius~ : Float = 6.0,
  test_id? : String,
) -> @ui_dsl.Node {
  @ui_dsl.column(
    width~,
    height~,
    radius~,
    style=@ui_dsl.Style::of([
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
    ]),
    test_id?,
    children=[],
  )
}
