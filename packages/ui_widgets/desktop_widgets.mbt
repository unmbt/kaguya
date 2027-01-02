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
  Loading
}

///|
/// Screen anchor placement for `toast_host` (all 6 Naive UI corners & centers).
#derive(Eq, Debug)
pub(all) enum ToastPlacement {
  TopLeft
  TopCenter
  TopRight
  BottomLeft
  BottomCenter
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
  priv max_count : Int32
}

///|
pub fn ToastStore::new(max_count~ : Int32 = 5) -> ToastStore {
  let limit = if max_count < 1 { 1 } else { max_count }
  { items: @ui_reactive.use_signal([]), next_id: 1, max_count: limit, }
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
  let limit = self.max_count
  self.items.update(fn(arr) {
    let next = arr.copy()
    next.push({ id, title, description, variant, duration_ms, closable, })
    while next.length() > limit {
      let _ = next.remove(0)
    }
    next
  })
  id
}

///|
/// Update an existing toast in-place (e.g. transitioning a `Loading` toast into
/// `Success` or `Danger` with a fresh auto-dismiss `duration_ms`).
pub fn ToastStore::update(
  self : ToastStore,
  id : Int32,
  title? : String,
  description? : String,
  variant? : ToastVariant,
  duration_ms? : Double,
  closable? : Bool,
) -> Unit {
  self.items.update(fn(arr) {
    let out : Array[ToastItem] = Array(capacity=arr.length())
    for item in arr {
      if item.id == id {
        out.push({
          id: item.id,
          title: match title {
            Some(v) => v
            None => item.title
          },
          description: match description {
            Some(v) => v
            None => item.description
          },
          variant: match variant {
            Some(v) => v
            None => item.variant
          },
          duration_ms: match duration_ms {
            Some(v) => v
            None => item.duration_ms
          },
          closable: match closable {
            Some(v) => v
            None => item.closable
          },
        })
      } else {
        out.push(item)
      }
    }
    out
  })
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
    Info => t.info
    Success => t.success
    Warning => t.warning
    Danger => t.danger
    Loading => t.accent_primary
  }
}

///|
fn toast_variant_glyph(variant : ToastVariant) -> String {
  match variant {
    Info => "i"
    Success => "✓"
    Warning => "!"
    Danger => "×"
    Loading => "…"
  }
}

///|
fn bind_toast_auto_dismiss(
  store : ToastStore,
  paused_ids? : Map[Int32, Bool],
) -> Unit {
  let remaining : Map[Int32, Double] = Map([])
  let last_dur : Map[Int32, Double] = Map([])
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
        last_dur.clear()
      }
      return
    }
    let active_ids : Map[Int32, Bool] = Map([])
    let expired : Array[Int32] = []
    for item in current {
      active_ids[item.id] = true
      if item.duration_ms <= 0.0 {
        remaining.remove(item.id)
        last_dur[item.id] = item.duration_ms
        continue
      }
      let is_paused = match paused_ids {
        Some(m) => m.get(item.id) == Some(true)
        None => false
      }
      if is_paused {
        continue
      }
      let prev_d = last_dur.get(item.id)
      let base_rem = if prev_d != Some(item.duration_ms) {
        last_dur[item.id] = item.duration_ms
        item.duration_ms
      } else {
        match remaining.get(item.id) {
          Some(v) => v
          None => item.duration_ms
        }
      }
      let left = base_rem - dt_ms
      if left <= 0.0 {
        expired.push(item.id)
        remaining.remove(item.id)
        last_dur.remove(item.id)
      } else {
        remaining[item.id] = left
      }
    }
    let stale : Array[Int32] = []
    remaining.each(fn(k, _) { if !active_ids.contains(k) { stale.push(k) } })
    last_dur.each(fn(k, _) {
      if !active_ids.contains(k) && !stale.contains(k) {
        stale.push(k)
      }
    })
    for k in stale {
      remaining.remove(k)
      last_dur.remove(k)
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
  if variant == ToastVariant::Loading {
    return loading_arc_spinner(size_px, 2.2)
  }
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
fn toast_icon_badge_dyn(
  variant_fn : () -> ToastVariant,
  size_px~ : Float = 22.0,
  glyph_size~ : Float = 12.0,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let v0 = @ui_reactive.untracked(variant_fn)
  let glyph = @ui_dsl.text_dyn(
    fn() { toast_variant_glyph(variant_fn()) },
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
    bg=toast_variant_accent(v0, t0),
    animate=@ui_dsl.theme_transition(),
    children=[glyph],
  )
  @ui_dsl.bind_visual_style(badge_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(toast_variant_accent(variant_fn(), t)),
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
/// `keep_alive_on_hover` pause-on-hover countdown, `Loading` spinner + in-place `update()`,
/// optional `action_label`/`on_action`, and all 6 screen placements.
pub fn toast_host(
  store : ToastStore,
  placement~ : ToastPlacement = ToastPlacement::TopRight,
  top_offset~ : Float = 72.0,
  keep_alive_on_hover~ : Bool = true,
  action_label? : String,
  on_action? : (ToastItem) -> Unit,
  render_action? : (ToastItem) -> @ui_dsl.Node?,
  test_id? : String,
) -> @ui_dsl.Node {
  let paused_ids : Map[Int32, Bool] = Map([])
  bind_toast_auto_dismiss(
    store,
    paused_ids?=if keep_alive_on_hover { Some(paused_ids) } else { None },
  )
  let is_center = placement == ToastPlacement::TopCenter ||
    placement == ToastPlacement::BottomCenter
  let (enter_tx, enter_ty, exit_tx, exit_ty) : (Float, Float, Float, Float) = match
    placement {
    TopCenter => (0.0, -14.0, 0.0, -14.0)
    BottomCenter => (0.0, 14.0, 0.0, 14.0)
    TopLeft | BottomLeft => (-36.0, 0.0, -36.0, 0.0)
    TopRight | BottomRight => (36.0, 0.0, 36.0, 0.0)
  }
  let list = @ui_dsl.for_each_reactive(
    fn() { store.items.get() },
    key=fn(item) { item.id },
    fn(tid_num, item_memo) {
      let item = item_memo.peek()
      let t0 = @ui_dsl.use_theme_peek()
      let title_node = @ui_dsl.text_dyn(
        fn() { item_memo.get().title },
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
      let desc_wrap = @ui_dsl.show(
        fn() { item_memo.get().description.length() > 0 },
        fn() {
          let desc_node = @ui_dsl.text_dyn(
            fn() { item_memo.get().description },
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
          desc_node
        },
      )
      let text_children : Array[@ui_dsl.Node] = [title_node, desc_wrap]
      if render_action is Some(ra) {
        if ra(item) is Some(custom_act) {
          text_children.push(
            @ui_dsl.row(padding=@ui_protocol.Edge::only(top=4.0), children=[
              custom_act,
            ]),
          )
        }
      } else if action_label is Some(act_lbl) {
        text_children.push(
          @ui_dsl.row(padding=@ui_protocol.Edge::only(top=4.0), children=[
            button(
              act_lbl,
              size=@ui_dsl.ControlSize::Tiny,
              variant=ButtonVariant::Ghost,
              test_id="toast-action-\{tid_num}",
              on_click=fn() {
                if on_action is Some(cb) {
                  cb(item_memo.peek())
                }
              },
            ),
          ]),
        )
      }
      let text_col = @ui_dsl.column(
        gap=3.0,
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        children=text_children,
      )
      let icon_slot = @ui_dsl.show(
        fn() { item_memo.get().variant == ToastVariant::Loading },
        fn() {
          toast_icon_badge(ToastVariant::Loading, size_px=22.0, glyph_size=12.0)
        },
      )
      let static_icon = @ui_dsl.show(
        fn() { item_memo.get().variant != ToastVariant::Loading },
        fn() {
          toast_icon_badge_dyn(
            fn() { item_memo.get().variant },
            size_px=22.0,
            glyph_size=12.0,
          )
        },
      )
      let close_slot = @ui_dsl.show(fn() { item_memo.get().closable }, fn() {
        toast_close_button(tid_num, fn() { store.dismiss(tid_num) })
      })
      let row_children : Array[@ui_dsl.Node] = [
        icon_slot, static_icon, text_col, close_slot,
      ]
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
      let progress_slot = @ui_dsl.show(
        fn() { item_memo.get().duration_ms > 0.0 },
        fn() {
          let cur_item = item_memo.peek()
          let progress_bar = @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(2.0),
            bg=toast_variant_accent(cur_item.variant, t0),
            children=[],
          )
          @ui_dsl.bind_visual_style(progress_bar, fn() {
            let t = @ui_dsl.use_theme()
            {
              ..@ui_protocol.VisualStyle::empty(),
              bg_color: Some(toast_variant_accent(item_memo.get().variant, t)),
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
            let dur = item_memo.peek().duration_ms
            if dur > 0.0 {
              @ui_protocol.emit_set_transition(
                progress_bar.id(),
                0xFFFFU,
                @ui_protocol.Transition::Tween(
                  duration_ms=Float::from_double(dur),
                  easing=@ui_protocol.Easing::Linear,
                ),
              )
              @ui_protocol.emit_set_transform(
                progress_bar.id(),
                @ui_protocol.Transform2D::scale(0.0, 1.0),
              )
            }
          })
          progress_bar
        },
      )
      let card_children : Array[@ui_dsl.Node] = [content_row, progress_slot]
      let card_props : Array[@ui_dsl.StyleProp] = [
        @ui_dsl.radius(12.0),
        @ui_dsl.clip_overflow(),
        @ui_dsl.pointer_events_none(enabled=false),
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
        test_id="toast-\{tid_num}",
        children=card_children,
      )
      if keep_alive_on_hover {
        let hover_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => paused_ids[tid_num] = true
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => paused_ids.remove(tid_num)
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          card.id(),
          @ui_protocol.EventKind::PointerEnter,
          hover_hid,
        )
        @ui_protocol.emit_bind_event(
          card.id(),
          @ui_protocol.EventKind::PointerLeave,
          hover_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          paused_ids.remove(tid_num)
          @ui_protocol.unregister_handler(hover_hid)
        })
      }
      let _ = @ui_reactive.use_effect(fn() {
        @ui_protocol.emit_set_semantics(card.id(), {
          ..@ui_protocol.A11yProps::empty(),
          role: Some(@ui_protocol.A11yRole::Alert),
          label: Some(item_memo.get().title),
          state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_POLITE),
        })
      })
      let is_bottom = placement == ToastPlacement::BottomLeft ||
        placement == ToastPlacement::BottomCenter ||
        placement == ToastPlacement::BottomRight
      let slot_spacer = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.h(10.0),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.pointer_events_none(),
        ]),
        children=[],
      )
      let slot_children : Array[@ui_dsl.Node] = if is_bottom {
        [slot_spacer, card]
      } else {
        [card, slot_spacer]
      }
      let slot_props : Array[@ui_dsl.StyleProp] = [
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.pointer_events_none(),
      ]
      if is_center {
        slot_props.push(@ui_dsl.align(@ui_protocol.Align::Center))
        slot_props.push(@ui_dsl.align_self(@ui_protocol.Align::Center))
      }
      let slot = @ui_dsl.column(
        style=@ui_dsl.Style::of(slot_props),
        children=slot_children,
      )
      @ui_dsl.animate_enter(
        slot,
        from_opacity=0.0,
        from_tx=enter_tx,
        from_ty=enter_ty,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.28,
          bounce=0.08,
        ),
      )
      slot
    },
    gap=0.0,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=300.0,
      easing=@ui_protocol.Easing::CubicBezier(0.4, 0.0, 0.2, 1.0),
    ),
    exit_opacity=0.0,
    exit_tx~,
    exit_ty~,
    exit_collapse_height=true,
  )
  match placement {
    TopLeft =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=top_offset,
        left=20.0,
        z_index=900,
        align=@ui_protocol.Align::Start,
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        test_id?,
        children=[list],
      )
    TopRight =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=top_offset,
        right=20.0,
        z_index=900,
        align=@ui_protocol.Align::End,
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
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
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        test_id?,
        children=[list],
      )
    BottomLeft =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=20.0,
        bottom=20.0,
        z_index=900,
        align=@ui_protocol.Align::Start,
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        test_id?,
        children=[list],
      )
    BottomCenter =>
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        bottom=20.0,
        left=0.0,
        right=0.0,
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        z_index=910,
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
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
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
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
  keep_alive_on_hover~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
  let paused_ids : Map[Int32, Bool] = Map([])
  bind_toast_auto_dismiss(
    store,
    paused_ids?=if keep_alive_on_hover { Some(paused_ids) } else { None },
  )
  let list = @ui_dsl.for_each_reactive(
    fn() { store.items.get() },
    key=fn(item) { item.id },
    fn(mid, item_memo) {
      let t0 = @ui_dsl.use_theme_peek()
      let msg_text_fn = fn() -> String {
        let it = item_memo.get()
        if it.description.length() > 0 {
          "\{it.title} — \{it.description}"
        } else {
          it.title
        }
      }
      let label_node = @ui_dsl.text_dyn(
        msg_text_fn,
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
      let loading_icon = @ui_dsl.show(
        fn() { item_memo.get().variant == ToastVariant::Loading },
        fn() {
          toast_icon_badge(ToastVariant::Loading, size_px=18.0, glyph_size=11.0)
        },
      )
      let static_icon = @ui_dsl.show(
        fn() { item_memo.get().variant != ToastVariant::Loading },
        fn() {
          toast_icon_badge_dyn(
            fn() { item_memo.get().variant },
            size_px=18.0,
            glyph_size=11.0,
          )
        },
      )
      let close_slot = @ui_dsl.show(fn() { item_memo.get().closable }, fn() {
        toast_close_button(mid, fn() { store.dismiss(mid) })
      })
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
          @ui_dsl.pointer_events_none(enabled=false),
          @ui_dsl.animate_layout(),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="message-\{mid}",
        children=[loading_icon, static_icon, label_wrap, close_slot],
      )
      if keep_alive_on_hover {
        let hover_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => paused_ids[mid] = true
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => paused_ids.remove(mid)
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          pill.id(),
          @ui_protocol.EventKind::PointerEnter,
          hover_hid,
        )
        @ui_protocol.emit_bind_event(
          pill.id(),
          @ui_protocol.EventKind::PointerLeave,
          hover_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          paused_ids.remove(mid)
          @ui_protocol.unregister_handler(hover_hid)
        })
      }
      let _ = @ui_reactive.use_effect(fn() {
        @ui_protocol.emit_set_semantics(pill.id(), {
          ..@ui_protocol.A11yProps::empty(),
          role: Some(@ui_protocol.A11yRole::Alert),
          label: Some(msg_text_fn()),
          state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_POLITE),
        })
      })
      let msg_spacer = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.h(8.0),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.pointer_events_none(),
        ]),
        children=[],
      )
      let msg_slot = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.align_self(@ui_protocol.Align::Center),
          @ui_dsl.pointer_events_none(),
        ]),
        children=[pill, msg_spacer],
      )
      @ui_dsl.animate_enter(
        msg_slot,
        from_opacity=0.0,
        from_tx=0.0,
        from_ty=-14.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.24,
          bounce=0.08,
        ),
      )
      msg_slot
    },
    gap=0.0,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=260.0,
      easing=@ui_protocol.Easing::CubicBezier(0.4, 0.0, 0.2, 1.0),
    ),
    exit_opacity=0.0,
    exit_ty=-10.0,
    exit_collapse_height=true,
  )
  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Fixed,
    top=top_offset,
    left=0.0,
    right=0.0,
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Center,
    z_index=910,
    style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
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
  let handle_hovered = @ui_reactive.use_signal(false)
  let handle_dragging = @ui_reactive.use_signal(false)
  let drag_start_pos : Ref[Float] = Ref(0.0)
  let drag_start_ratio : Ref[Float] = Ref(ratio.peek())
  let root_rect_ref : Ref[@ui_dsl.NodeRect] = Ref({
    x: 0.0,
    y: 0.0,
    width: 0.0,
    height: 0.0,
  })
  let resize_cursor = if vertical {
    @ui_protocol.CursorIcon::NsResize
  } else {
    @ui_protocol.CursorIcon::EwResize
  }
  let handle = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(resize_cursor),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if handle_hovered.get() || handle_dragging.get() {
          t.accent_primary
        } else {
          t.border
        }
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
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
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        ..
      ) => handle_hovered.set(true)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        ..
      ) => handle_hovered.set(false)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x~,
        y~,
        button~,
        ..
      ) if button == b'\x00' => {
        handle_dragging.set(true)
        drag_start_pos.val = if vertical { y } else { x }
        drag_start_ratio.val = ratio.peek()
      }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x~,
        y~,
        ..
      ) =>
        if handle_dragging.peek() {
          let r = root_rect_ref.val
          let span_raw = if vertical { r.height } else { r.width }
          let span = if span_raw > (12.0 : Float) {
            span_raw - (6.0 : Float)
          } else {
            (400.0 : Float)
          }
          let cur_pos = if vertical { y } else { x }
          let delta = cur_pos - drag_start_pos.val
          ratio.set(clamp_ratio(drag_start_ratio.val + delta / span))
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => handle_dragging.set(false)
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
    @ui_protocol.EventKind::PointerEnter,
    handle_hid,
  )
  @ui_protocol.emit_bind_event(
    handle.id,
    @ui_protocol.EventKind::PointerLeave,
    handle_hid,
  )
  @ui_protocol.emit_bind_event(
    handle.id,
    @ui_protocol.EventKind::PointerDown,
    handle_hid,
  )
  @ui_protocol.emit_bind_event(
    handle.id,
    @ui_protocol.EventKind::PointerMove,
    handle_hid,
  )
  @ui_protocol.emit_bind_event(
    handle.id,
    @ui_protocol.EventKind::PointerUp,
    handle_hid,
  )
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
  let root = if vertical {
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
  let rect_sig = @ui_dsl.use_node_rect(root)
  let _ = @ui_reactive.use_effect(fn() { root_rect_ref.val = rect_sig.get() })
  root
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
  let mut icon = ""
  for item in items {
    if item.id == mi.id {
      shortcut = item.shortcut
      destructive = item.destructive
      icon = item.icon
    }
  }
  let display_lbl = if icon.is_empty() {
    mi.label
  } else {
    "\{icon} \{mi.label}"
  }
  let label_node = @ui_dsl.text(
    display_lbl,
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
  title_dyn? : () -> String,
  side~ : DrawerSide = DrawerSide::Right,
  size~ : Float = 360.0,
  min_size~ : Float = 220.0,
  max_size~ : Float = 720.0,
  resizable~ : Bool = false,
  header_extra? : () -> @ui_dsl.Node,
  footer? : () -> @ui_dsl.Node,
  show_mask~ : Bool = true,
  mask_closable~ : Bool = true,
  close_on_esc~ : Bool = true,
  focus_trap? : @ui_base.FocusTrapState,
  restore_focus_to? : @ui_protocol.NodeId,
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let eff_min_size = if min_size <= max_size { min_size } else { max_size }
  let eff_max_size = if max_size >= min_size { max_size } else { min_size }
  let cur_size = @ui_reactive.use_signal(size)
  let trap = match focus_trap {
    Some(t) => t
    None =>
      @ui_base.FocusTrapState::new(focusable_ids=[
        "drawer-panel", "drawer-close",
      ])
  }
  let _ = @ui_reactive.use_effect(fn() {
    if !open.get() && trap.is_active() {
      let _ = trap.deactivate()
    }
  })
  let close = fn() {
    if open.peek() {
      let _ = trap.deactivate()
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
        let title_node = match title_dyn {
          Some(tfn) =>
            @ui_dsl.text_dyn(
              tfn,
              size=16.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color=t0.text_primary,
              animate=@ui_dsl.theme_transition(),
            )
          None =>
            @ui_dsl.text(
              title,
              size=16.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color=t0.text_primary,
              animate=@ui_dsl.theme_transition(),
            )
        }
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
        let close_btn = desktop_close_icon_button(
          label="Close",
          test_id?=close_tid,
          on_press=close,
        )
        let header_right_kids : Array[@ui_dsl.Node] = []
        if header_extra is Some(he) {
          header_right_kids.push(he())
        }
        header_right_kids.push(close_btn)
        let header_row = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.gap(12.0),
          ]),
          children=[
            title_node,
            @ui_dsl.row(
              gap=8.0,
              align=@ui_protocol.Align::Center,
              children=header_right_kids,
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
        let body_scroll = @ui_dsl.scroll_container(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.min_height(@ui_protocol.Size::Px(0.0)),
          ]),
          width=@ui_protocol.Size::Fill,
          children=[
            @ui_dsl.column(
              width=@ui_protocol.Size::Fill,
              gap=10.0,
              children=children(),
            ),
          ],
        )
        let panel_children : Array[@ui_dsl.Node] = [
          header_row, hairline, body_scroll,
        ]
        if footer is Some(ftr) {
          panel_children.push(
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Px(1.0),
              style=@ui_dsl.Style::of([
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
              ]),
              children=[],
            ),
          )
          panel_children.push(
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=8.0,
              align=@ui_protocol.Align::Center,
              justify=@ui_protocol.Justify::End,
              test_id?=test_id.map(fn(p) { "\{p}-footer" }),
              children=[ftr()],
            ),
          )
        }
        if resizable {
          let is_horiz = side == DrawerSide::Left || side == DrawerSide::Right
          let handle_cursor = if is_horiz {
            @ui_protocol.CursorIcon::EwResize
          } else {
            @ui_protocol.CursorIcon::NsResize
          }
          let resizer = match side {
            Right =>
              @ui_dsl.row(
                position=@ui_protocol.PositionMode::Absolute,
                left=0.0,
                top=0.0,
                bottom=0.0,
                width=@ui_protocol.Size::Px(6.0),
                style=@ui_dsl.Style::of([@ui_dsl.cursor(handle_cursor)]),
                test_id?=test_id.map(fn(p) { "\{p}-resizer" }),
                children=[],
              )
            Left =>
              @ui_dsl.row(
                position=@ui_protocol.PositionMode::Absolute,
                right=0.0,
                top=0.0,
                bottom=0.0,
                width=@ui_protocol.Size::Px(6.0),
                style=@ui_dsl.Style::of([@ui_dsl.cursor(handle_cursor)]),
                test_id?=test_id.map(fn(p) { "\{p}-resizer" }),
                children=[],
              )
            Bottom =>
              @ui_dsl.row(
                position=@ui_protocol.PositionMode::Absolute,
                left=0.0,
                right=0.0,
                top=0.0,
                height=@ui_protocol.Size::Px(6.0),
                style=@ui_dsl.Style::of([@ui_dsl.cursor(handle_cursor)]),
                test_id?=test_id.map(fn(p) { "\{p}-resizer" }),
                children=[],
              )
            Top =>
              @ui_dsl.row(
                position=@ui_protocol.PositionMode::Absolute,
                left=0.0,
                right=0.0,
                bottom=0.0,
                height=@ui_protocol.Size::Px(6.0),
                style=@ui_dsl.Style::of([@ui_dsl.cursor(handle_cursor)]),
                test_id?=test_id.map(fn(p) { "\{p}-resizer" }),
                children=[],
              )
          }
          let dragging : Ref[Bool] = Ref(false)
          let start_coord : Ref[Float] = Ref(0.0)
          let start_sz : Ref[Float] = Ref(size)
          let r_hid = @ui_protocol.register_handler(fn(ev) {
            match ev {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerDown,
                button~,
                x~,
                y~,
                ..
              ) if button == b'\x00' => {
                dragging.val = true
                start_coord.val = if is_horiz { x } else { y }
                start_sz.val = cur_size.peek()
              }
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerMove,
                x~,
                y~,
                ..
              ) =>
                if dragging.val {
                  let delta = match side {
                    Right => start_coord.val - x
                    Left => x - start_coord.val
                    Bottom => start_coord.val - y
                    Top => y - start_coord.val
                  }
                  let raw = start_sz.val + delta
                  let clamped = if raw < eff_min_size {
                    eff_min_size
                  } else if raw > eff_max_size {
                    eff_max_size
                  } else {
                    raw
                  }
                  cur_size.set(clamped)
                }
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerUp,
                ..
              ) => dragging.val = false
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            resizer.id(),
            @ui_protocol.EventKind::PointerDown,
            r_hid,
          )
          @ui_protocol.emit_bind_event(
            resizer.id(),
            @ui_protocol.EventKind::PointerMove,
            r_hid,
          )
          @ui_protocol.emit_bind_event(
            resizer.id(),
            @ui_protocol.EventKind::PointerUp,
            r_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(r_hid)
          })
          panel_children.push(resizer)
        }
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
              width=@ui_protocol.Size::Px(cur_size.peek()),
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
              width=@ui_protocol.Size::Px(cur_size.peek()),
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
              height=@ui_protocol.Size::Px(cur_size.peek()),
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
              height=@ui_protocol.Size::Px(cur_size.peek()),
              z_index=600,
              style=panel_style,
              test_id?,
              children=panel_children,
            )
        }
        if resizable {
          @ui_dsl.bind_layout_style(panel, fn() {
            let sz = cur_size.get()
            match side {
              Left | Right =>
                {
                  ..@ui_protocol.LayoutStyle::empty(),
                  width: Some(@ui_protocol.Size::Px(sz)),
                }
              Top | Bottom =>
                {
                  ..@ui_protocol.LayoutStyle::empty(),
                  height: Some(@ui_protocol.Size::Px(sz)),
                }
            }
          })
        }
        trap.set_focusable_nodes([panel.id(), close_btn.id()])
        trap.activate(restore_node?=restore_focus_to)
        @ui_reactive.on_cleanup(fn() { let _ = trap.deactivate() })
        @ui_protocol.emit_set_semantics(panel.id(), {
          role: Some(@ui_protocol.A11yRole::Dialog),
          label: Some(title),
          value: None,
          description: None,
          state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
        })
        let key_hid = @ui_protocol.register_handler(fn(ev) {
          match ev {
            @ui_protocol.EventFrame::Key(
              kind=@ui_protocol.EventKind::KeyDown,
              key_code~,
              modifiers~,
              ..
            ) =>
              if close_on_esc && key_code == @ui_protocol.KEY_ESCAPE {
                close()
              } else {
                ignore(trap.handle_tab(key_code, modifiers))
              }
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
/// Hover tooltip wrapping a trigger node with 12-way `@ui_base.FloatingPlacement`,
/// viewport-aware `flip`/`shift` clamping, optional `delay_ms`, optional arrow,
/// Naive UI light-mode dark inverted surface (`inverted=true`), and `pointer_events_none`.
pub fn tooltip(
  text : String,
  trigger : @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::Top,
  delay_ms~ : Float = 0.0,
  show_arrow~ : Bool = true,
  inverted~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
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
  let tip_bg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if inverted && t.mode == @ui_dsl.ThemeMode::Light {
      @ui_protocol.Color::hex(0x1F2225U)
    } else {
      t.bg_surface_elevated
    }
  }
  let tip_fg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if inverted && t.mode == @ui_dsl.ThemeMode::Light {
      @ui_protocol.Color::hex(0xF8FAFCU)
    } else {
      t.text_primary
    }
  }
  let tip_border = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if inverted && t.mode == @ui_dsl.ThemeMode::Light {
      @ui_protocol.Color::hex(0x1F2225U)
    } else {
      t.border_subtle
    }
  }
  let tip_arrow_coords : @ui_reactive.Signal[(Float, Float)] = @ui_reactive.use_signal(
    ((14.0 : Float), (10.0 : Float)),
  )
  @ui_base.headless_tooltip(
    placement~,
    offset=8.0,
    padding=8.0,
    flip=true,
    shift=true,
    delay_ms~,
    fallback_width=est_w,
    fallback_height=est_h,
    z_index=800,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=120.0,
      easing=@ui_dsl.easing_accelerate(),
    ),
    exit_opacity=0.0,
    exit_ty=4.0,
    on_position_computed=fn(pos, ar, fw, fh) {
      let next_arrow = @ui_base.compute_floating_arrow(
        pos.placement,
        ar,
        pos.x,
        pos.y,
        fw,
        fh,
        arrow_size=8.5,
        edge_padding=10.0,
      )
      if tip_arrow_coords.peek() != next_arrow {
        tip_arrow_coords.set(next_arrow)
      }
    },
    test_id?,
    render_trigger=fn(_) { trigger },
    render_content=fn(resolved_placement) {
      let t0 = @ui_dsl.use_theme_peek()
      let tip_text = @ui_dsl.text(
        text,
        size=12.5,
        weight=@ui_protocol.FontWeight::Medium,
        color=tip_fg(t0),
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(tip_text, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 12.5,
          weight: @ui_protocol.FontWeight::Medium,
          color: tip_fg(t),
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let tip_children : Array[@ui_dsl.Node] = [tip_text]
      if show_arrow {
        tip_children.push(
          popover_arrow_node_dyn(
            resolved_placement,
            fn() { tip_bg(@ui_dsl.use_theme()) },
            fn() { tip_border(@ui_dsl.use_theme()) },
            arrow_coords=tip_arrow_coords,
          ),
        )
      }
      let tip = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        z_index=800,
        style=@ui_dsl.Style::of([
          @ui_dsl.max_width(@ui_protocol.Size::Px(280.0)),
          @ui_dsl.pad_xy(10.0, 6.0),
          @ui_dsl.pointer_events_none(),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.bg_dyn(fn() { tip_bg(@ui_dsl.use_theme()) }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), tip_border(@ui_dsl.use_theme()))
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
        children=tip_children,
      )
      @ui_dsl.animate_enter(
        tip,
        from_opacity=0.0,
        from_ty=4.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=140.0,
          easing=@ui_dsl.easing_decelerate(),
        ),
      )
      tip
    },
  )
}

///|
pub(all) struct MenuActionItem {
  id : String
  label : String
  shortcut : String
  disabled : Bool
  destructive : Bool
  icon : String
  is_divider : Bool
  group_label : String
  children : Array[MenuActionItem]
  on_select : () -> Unit
}

///|
pub fn MenuActionItem::new(
  id~ : String,
  label~ : String,
  shortcut~ : String = "",
  disabled~ : Bool = false,
  destructive~ : Bool = false,
  icon~ : String = "",
  children~ : Array[MenuActionItem] = [],
  on_select : () -> Unit,
) -> MenuActionItem {
  {
    id,
    label,
    shortcut,
    disabled,
    destructive,
    icon,
    is_divider: false,
    group_label: "",
    children,
    on_select,
  }
}

///|
/// Construct a horizontal divider separator inside `dropdown_menu` / `context_menu`.
pub fn MenuActionItem::divider(id~ : String = "divider") -> MenuActionItem {
  {
    id,
    label: "",
    shortcut: "",
    disabled: true,
    destructive: false,
    icon: "",
    is_divider: true,
    group_label: "",
    children: [],
    on_select: fn() {  },
  }
}

///|
/// Construct a non-interactive section group header inside `dropdown_menu`.
pub fn MenuActionItem::group(id~ : String, label~ : String) -> MenuActionItem {
  {
    id,
    label,
    shortcut: "",
    disabled: true,
    destructive: false,
    icon: "",
    is_divider: false,
    group_label: label,
    children: [],
    on_select: fn() {  },
  }
}

///|
/// Dropdown menu with shortcut badges, custom `trigger_node` slot, `Hover`/`Click` trigger,
/// viewport `flip`/`shift` collision avoidance, dividers, group labels, icons, submenus,
/// and keyboard dismissal.
pub fn dropdown_menu(
  trigger_label : String,
  items : Array[MenuActionItem],
  trigger_node? : @ui_dsl.Node,
  trigger_mode~ : PopoverTrigger = PopoverTrigger::Click,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::BottomStart,
  open? : @ui_reactive.Signal[Bool],
  test_id? : String,
) -> @ui_dsl.Node {
  let open_sig = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let base_items : Array[@ui_base.HeadlessMenuItem] = []
  let non_closing_ids : Array[String] = []
  for item in items {
    base_items.push({ id: item.id, label: item.label, disabled: item.disabled, })
    if !item.children.is_empty() ||
      item.is_divider ||
      !item.group_label.is_empty() {
      non_closing_ids.push(item.id)
    }
  }
  let trig_hov : Ref[Bool] = Ref(false)
  let menu_hov : Ref[Bool] = Ref(false)
  let hover_closing : Ref[Bool] = Ref(false)
  let hover_elapsed : Ref[Double] = Ref(0.0)
  let hover_timer_on : Ref[Bool] = Ref(false)
  let stop_hover_timer = fn() {
    hover_closing.val = false
    hover_elapsed.val = 0.0
    if hover_timer_on.val {
      hover_timer_on.val = false
      @ui_protocol.end_frame_timer()
    }
  }
  let schedule_hover_close = fn() {
    if trig_hov.val || menu_hov.val {
      return
    }
    hover_closing.val = true
    hover_elapsed.val = 0.0
    if !hover_timer_on.val {
      hover_timer_on.val = true
      @ui_protocol.begin_frame_timer()
    }
  }
  if trigger_mode == PopoverTrigger::Hover {
    @ui_dsl.on_frame_step(fn(dt_ms) {
      if !hover_closing.val || dt_ms <= 0.0 {
        return
      }
      if trig_hov.val || menu_hov.val {
        stop_hover_timer()
        return
      }
      hover_elapsed.val = hover_elapsed.val + dt_ms
      if hover_elapsed.val >= 120.0 {
        stop_hover_timer()
        open_sig.set(false)
      }
    })
  }
  @ui_reactive.on_cleanup(fn() { stop_hover_timer() })
  let clean_label = if trigger_label.has_suffix(" v") ||
    trigger_label.has_suffix(" ▾") {
    trigger_label[0:trigger_label.length() - 2].to_owned()
  } else {
    trigger_label
  }
  let t0 = @ui_dsl.use_theme_peek()
  let trigger_tid = match test_id {
    Some(tid) => "\{tid}-trigger"
    None => "dropdown-trigger"
  }
  let trigger = match trigger_node {
    Some(custom_node) => {
      let wrap = @ui_dsl.row(test_id=trigger_tid, children=[custom_node])
      if trigger_mode == PopoverTrigger::Hover {
        let hid = @ui_protocol.register_handler(fn(ev) {
          match ev {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => {
              trig_hov.val = true
              stop_hover_timer()
              open_sig.set(true)
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => {
              trig_hov.val = false
              schedule_hover_close()
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => open_sig.update(fn(v) { !v })
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          wrap.id(),
          @ui_protocol.EventKind::PointerEnter,
          hid,
        )
        @ui_protocol.emit_bind_event(
          wrap.id(),
          @ui_protocol.EventKind::PointerLeave,
          hid,
        )
        @ui_protocol.emit_bind_event(
          wrap.id(),
          @ui_protocol.EventKind::Click,
          hid,
        )
        @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
        wrap
      } else {
        @ui_base.headless_button(wrap, clean_label, on_press=fn() {
          open_sig.update(fn(v) { !v })
        })
      }
    }
    None => {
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
      if trigger_mode == PopoverTrigger::Hover {
        let hov_hid = @ui_protocol.register_handler(fn(ev) {
          match ev {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => {
              trig_hov.val = true
              stop_hover_timer()
              open_sig.set(true)
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => {
              trig_hov.val = false
              schedule_hover_close()
            }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          trigger_row.id(),
          @ui_protocol.EventKind::PointerEnter,
          hov_hid,
        )
        @ui_protocol.emit_bind_event(
          trigger_row.id(),
          @ui_protocol.EventKind::PointerLeave,
          hov_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(hov_hid)
        })
      }
      @ui_base.headless_button(trigger_row, clean_label, on_press=fn() {
        open_sig.update(fn(v) { !v })
      })
    }
  }
  let trigger_rect = @ui_dsl.use_node_rect(trigger)
  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let menu_tid = match test_id {
    Some(tid) => Some("\{tid}-menu")
    None => None
  }
  let backdrop_layer = if trigger_mode == PopoverTrigger::Hover {
    @ui_dsl.group(children=[])
  } else {
    @ui_dsl.show(fn() { open_sig.get() }, fn() {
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
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => open_sig.set(false)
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
  }
  let menu_layer = @ui_base.headless_menu(
    open_sig,
    base_items,
    non_closing_ids~,
    label=clean_label,
    on_select=fn(chosen_id) {
      for item in items {
        if item.id == chosen_id &&
          !item.disabled &&
          item.children.is_empty() &&
          !item.is_divider &&
          item.group_label.is_empty() {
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
      let mut matched_item : MenuActionItem? = None
      for it in items {
        if it.id == mi.id {
          matched_item = Some(it)
          break
        }
      }
      match matched_item {
        Some(it) if it.is_divider =>
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=6.0),
            children=[divider()],
          )
        Some(it) if !it.group_label.is_empty() => {
          let grp_txt = @ui_dsl.text(
            it.group_label,
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_dsl.use_theme_peek().text_muted,
          )
          @ui_dsl.bind_text_style(grp_txt, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 11.0,
              weight: @ui_protocol.FontWeight::SemiBold,
              color: t.text_muted,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=10.0),
            children=[grp_txt],
          )
        }
        Some(it) if !it.children.is_empty() => {
          let sub_open = @ui_reactive.use_signal(false)
          let sub_lbl = @ui_dsl.text(
            if it.icon.is_empty() {
              it.label
            } else {
              "\{it.icon} \{it.label}"
            },
            size=13.0,
            color=@ui_dsl.use_theme_peek().text_primary,
          )
          @ui_dsl.bind_text_style(sub_lbl, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 13.0,
              weight: @ui_protocol.FontWeight::Regular,
              color: t.text_primary,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          let sub_chev = @ui_dsl.text_dyn(
            fn() { if sub_open.get() { "▾" } else { "▸" } },
            size=11.0,
            color=@ui_dsl.use_theme_peek().text_muted,
          )
          @ui_dsl.bind_text_style(sub_chev, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 11.0,
              weight: @ui_protocol.FontWeight::Regular,
              color: t.text_muted,
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          let hdr = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 6.0),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if sub_open.get() || highlighted() {
                  t.bg_surface_secondary
                } else {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                }
              }),
            ]),
            test_id="menu-item-\{mi.id}",
            children=[sub_lbl, sub_chev],
          )
          let sub_hid = @ui_protocol.register_handler(fn(ev) {
            match ev {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::Click,
                ..
              ) => sub_open.update(fn(v) { !v })
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            hdr.id(),
            @ui_protocol.EventKind::Click,
            sub_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(sub_hid)
          })
          @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
            hdr,
            @ui_dsl.show(fn() { sub_open.get() }, fn() {
              // Build child nodes lazily inside `show` so re-opening never reuses destroyed NodeIds.
              let sub_rows : Array[@ui_dsl.Node] = []
              for child in it.children {
                let ch = child
                sub_rows.push(
                  button(
                    ch.label,
                    variant=if ch.destructive {
                      ButtonVariant::Danger
                    } else {
                      ButtonVariant::Ghost
                    },
                    size=@ui_dsl.ControlSize::Small,
                    disabled=ch.disabled,
                    test_id="menu-item-\{ch.id}",
                    on_click=fn() {
                      open_sig.set(false)
                      (ch.on_select)()
                    },
                  ),
                )
              }
              @ui_dsl.column(
                width=@ui_protocol.Size::Fill,
                padding=@ui_protocol.Edge::only(left=12.0),
                gap=2.0,
                children=sub_rows,
              )
            }),
          ])
        }
        _ => desktop_menu_item_row(mi, items, highlighted, "menu-item-\{mi.id}")
      }
    },
    render_container=fn(menu_children) {
      let menu_card = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=720,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(216.0),
          @ui_dsl.min_width(@ui_protocol.Size::Px(176.0)),
          @ui_dsl.max_width(@ui_protocol.Size::Px(280.0)),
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
      let card_rect = @ui_dsl.use_node_rect(menu_card)
      let card_size = @ui_reactive.use_memo(fn() {
        let cr = card_rect.get()
        (
          if cr.width > (1.0 : Float) {
            cr.width
          } else {
            (196.0 : Float)
          },
          if cr.height > (1.0 : Float) {
            cr.height
          } else {
            Float::from_int(items.length() * 32 + 12)
          },
        )
      })
      @ui_dsl.bind_layout_style(menu_card, fn() {
        let ar = trigger_rect.get()
        let (mw, mh) = card_size.get()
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
          anchor=ar,
          floating_width=mw,
          floating_height=mh,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement~,
          offset=6.0,
          padding=8.0,
          flip=true,
          shift=true,
        )
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
          z_index: Some(720),
        }
      })
      if trigger_mode == PopoverTrigger::Hover {
        let mhov_hid = @ui_protocol.register_handler(fn(ev) {
          match ev {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => {
              menu_hov.val = true
              stop_hover_timer()
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => {
              menu_hov.val = false
              schedule_hover_close()
            }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          menu_card.id(),
          @ui_protocol.EventKind::PointerEnter,
          mhov_hid,
        )
        @ui_protocol.emit_bind_event(
          menu_card.id(),
          @ui_protocol.EventKind::PointerLeave,
          mhov_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          menu_hov.val = false
          @ui_protocol.unregister_handler(mhov_hid)
        })
      }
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
          easing=@ui_dsl.easing_decelerate(),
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
          ..
        ) => open.set(false)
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
      @ui_dsl.on_mounted(fn() {
        if open.peek() {
          @ui_protocol.request_focus(menu_card.id())
        }
      })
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
  focus_trap? : @ui_base.FocusTrapState,
  restore_focus_to? : @ui_protocol.NodeId,
  test_id? : String,
  on_confirm~ : () -> Unit,
  on_cancel~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let trap = match focus_trap {
    Some(t) => t
    None =>
      @ui_base.FocusTrapState::new(focusable_ids=[
        "alert-cancel", "alert-confirm", "alert-close",
      ])
  }
  let _ = @ui_reactive.use_effect(fn() {
    if !open.get() && trap.is_active() {
      let _ = trap.deactivate()
    }
  })
  let close = fn() {
    let _ = trap.deactivate()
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
      let close_btn = desktop_close_icon_button(
        label="Close",
        test_id?=close_tid,
        on_press=close,
      )
      let header_row = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
          @ui_dsl.gap(12.0),
        ]),
        children=[title_node, close_btn],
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
      let cancel_btn = button(
        cancel_label,
        variant=ButtonVariant::Secondary,
        test_id=cancel_tid,
        on_click=close,
      )
      let confirm_btn = button(
        confirm_label,
        variant=if destructive {
          ButtonVariant::Danger
        } else {
          ButtonVariant::Primary
        },
        destructive~,
        test_id=confirm_tid,
        on_click=fn() {
          let _ = trap.deactivate()
          open.set(false)
          on_confirm()
        },
      )
      let action_row = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(8.0),
          @ui_dsl.justify(@ui_protocol.Justify::End),
          @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=4.0)),
        ]),
        children=[cancel_btn, confirm_btn],
      )
      let dialog_card = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(420.0),
          @ui_dsl.pad(20.0),
          @ui_dsl.gap(14.0),
          @ui_dsl.pointer_events_none(enabled=false),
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
      trap.set_focusable_nodes([
        dialog_card.id(),
        cancel_btn.id(),
        confirm_btn.id(),
        close_btn.id(),
      ])
      trap.activate(restore_node?=restore_focus_to)
      @ui_reactive.on_cleanup(fn() { let _ = trap.deactivate() })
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
            modifiers~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ESCAPE {
              close()
            } else {
              ignore(trap.handle_tab(key_code, modifiers))
            }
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
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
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
/// Floating confirmation popover anchored to any trigger button or arbitrary `trigger_node`
/// (`PositionMode::Fixed`, 12-way placement with flip/shift, compact small buttons,
/// optional `confirm_variant`, async `loading` state, and click-outside backdrop).
pub fn popconfirm(
  trigger_label : String,
  message : String,
  confirm_label~ : String = "Confirm",
  cancel_label~ : String = "Cancel",
  trigger_node? : @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::Top,
  confirm_variant~ : ButtonVariant = ButtonVariant::Danger,
  open? : @ui_reactive.Signal[Bool],
  loading? : @ui_reactive.Signal[Bool],
  on_cancel~ : () -> Unit = fn() {  },
  test_id? : String,
  on_confirm~ : () -> Unit,
) -> @ui_dsl.Node {
  let open = match open {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let is_loading = fn() {
    match loading {
      Some(s) => s.get()
      None => false
    }
  }
  let close = fn() {
    if !@ui_reactive.untracked(is_loading) {
      open.set(false)
    }
  }
  // Auto-close when async `loading` transitions from true -> false.
  let was_loading : Ref[Bool] = Ref(false)
  if loading is Some(load_sig) {
    let _ = @ui_reactive.use_effect(fn() {
      let cur = load_sig.get()
      if was_loading.val && !cur && open.peek() {
        open.set(false)
      }
      was_loading.val = cur
    })
  }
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
  let trigger = match trigger_node {
    Some(custom) => {
      let wrap = @ui_dsl.row(test_id?=trigger_tid, children=[custom])
      @ui_base.headless_button(wrap, trigger_label, on_press=fn() {
        open.update(fn(v) { !v })
      })
    }
    None =>
      button(
        trigger_label,
        variant=ButtonVariant::Danger,
        test_id?=trigger_tid,
        on_click=fn() { open.update(fn(v) { !v }) },
      )
  }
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
                size=@ui_dsl.ControlSize::Small,
                disabled_when=is_loading,
                test_id?=cancel_tid,
                on_click=fn() {
                  close()
                  on_cancel()
                },
              ),
              @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
                @ui_dsl.show(is_loading, fn() { loading_arc_spinner(14.0, 2.0) }),
                button(
                  confirm_label,
                  variant=confirm_variant,
                  size=@ui_dsl.ControlSize::Small,
                  disabled_when=is_loading,
                  test_id?=confirm_tid,
                  on_click=fn() {
                    if loading is None {
                      open.set(false)
                    }
                    on_confirm()
                  },
                ),
              ]),
            ],
          ),
        ],
      )
      let card_rect_sig = @ui_dsl.use_node_rect(card)
      let card_size = @ui_reactive.use_memo(fn() {
        let cr = card_rect_sig.get()
        (
          if cr.width > (1.0 : Float) {
            cr.width
          } else {
            est_w
          },
          if cr.height > (1.0 : Float) {
            cr.height
          } else {
            est_h
          },
        )
      })
      @ui_dsl.bind_layout_style(card, fn() {
        let r = rect_sig.get()
        let (card_w, card_h) = card_size.get()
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
          floating_width=card_w,
          floating_height=card_h,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement~,
          offset=8.0,
          padding=8.0,
          flip=true,
          shift=true,
        )
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
          z_index: Some(720),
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
      @ui_dsl.on_mounted(fn() {
        if open.peek() {
          @ui_protocol.request_focus(card.id())
        }
      })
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
/// Button placement layout for `number_input` (matching Naive UI `n-input-number`).
#derive(Eq, Debug)
pub(all) enum NumberInputButtonPlacement {
  Right
  Both
}

///|
/// Size preset for `number_input` (`Tiny` 22px, `Small` 28px, `Medium` 34px, `Large` 40px).
#derive(Eq, Debug)
pub(all) enum NumberInputSize {
  Tiny
  Small
  Medium
  Large
}

///|
/// Validation status visual state for `number_input`.
#derive(Eq, Debug)
pub(all) enum NumberInputStatus {
  Default
  Warning
  Error
}

///|
fn num_pow10(p : Int32) -> Double {
  let clamped = if p < 0 { 0 } else if p > 12 { 12 } else { p }
  let mut acc = 1.0
  for _ in 0..<clamped {
    acc = acc * 10.0
  }
  acc
}

///|
fn num_round_precision(v : Double, p : Int32) -> Double {
  let clamped = if p < 0 { 0 } else if p > 12 { 12 } else { p }
  let factor = num_pow10(clamped)
  let scaled = v * factor
  let rounded_scaled = if scaled >= 0.0 {
    (scaled + 0.5).floor()
  } else {
    (scaled - 0.5).ceil()
  }
  let res = rounded_scaled / factor
  if res == 0.0 {
    0.0
  } else {
    res
  }
}

///|
fn num_clean_float(v : Double) -> Double {
  if v == 0.0 {
    return 0.0
  }
  if v.abs() < 1.0e12 {
    num_round_precision(v, 10)
  } else {
    v
  }
}

///|
fn num_format_fixed(v : Double, precision : Int32) -> String {
  let cp = if precision < 0 {
    0
  } else if precision > 10 {
    10
  } else {
    precision
  }
  let rounded = num_round_precision(v, cp)
  let neg = rounded < 0.0
  let mag = if neg { -rounded } else { rounded }
  if mag > 1.0e14 {
    return "\{rounded}"
  }
  let factor = num_pow10(cp)
  let scaled_i = (mag * factor + 0.5).floor().to_int64()
  let factor_i = factor.to_int64()
  let int_part = scaled_i / factor_i
  let frac_part = scaled_i % factor_i
  let sign = if neg && scaled_i > 0L { "-" } else { "" }
  if cp == 0 {
    "\{sign}\{int_part}"
  } else {
    let raw_frac = "\{frac_part}"
    let sb = StringBuilder(capacity=sign.length() + 24)
    sb.write_string(sign)
    sb.write_string("\{int_part}.")
    let pad_zeros = cp - raw_frac.length()
    for _ in 0..<pad_zeros {
      sb.write_char('0')
    }
    sb.write_string(raw_frac)
    sb.to_string()
  }
}

///|
fn num_format_default(v : Double) -> String {
  let clean = num_clean_float(v)
  if clean == clean.trunc() && clean.abs() < 1.0e15 {
    let i = clean.to_int64()
    "\{i}"
  } else {
    "\{clean}"
  }
}

///|
fn num_parse_strict(raw : String) -> Double? {
  let chars : Array[Char] = []
  for ch in raw {
    chars.push(ch)
  }
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi &&
        (
          chars[lo] == ' ' ||
          chars[lo] == '\t' ||
          chars[lo] == '\n' ||
          chars[lo] == '\r'
        ) {
    lo = lo + 1
  }
  while hi > lo &&
        (
          chars[hi - 1] == ' ' ||
          chars[hi - 1] == '\t' ||
          chars[hi - 1] == '\n' ||
          chars[hi - 1] == '\r'
        ) {
    hi = hi - 1
  }
  if lo >= hi {
    return None
  }
  let mut i = lo
  let mut neg = false
  if chars[i] == '-' {
    neg = true
    i = i + 1
  } else if chars[i] == '+' {
    i = i + 1
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_div = 10.0
  let mut seen_dot = false
  let mut has_digit = false
  while i < hi {
    let c = chars[i]
    if c >= '0' && c <= '9' {
      has_digit = true
      let d = (c.to_int() - '0'.to_int()).to_double()
      if !seen_dot {
        int_part = int_part * 10.0 + d
      } else {
        frac_part = frac_part + d / frac_div
        frac_div = frac_div * 10.0
      }
      i = i + 1
    } else if c == '.' && !seen_dot {
      seen_dot = true
      i = i + 1
    } else if (c == 'e' || c == 'E') && has_digit {
      i = i + 1
      let mut exp_neg = false
      if i < hi && chars[i] == '-' {
        exp_neg = true
        i = i + 1
      } else if i < hi && chars[i] == '+' {
        i = i + 1
      }
      let mut exp_val = 0
      let mut exp_digits = false
      while i < hi && chars[i] >= '0' && chars[i] <= '9' {
        exp_digits = true
        if exp_val < 300 {
          exp_val = exp_val * 10 + (chars[i].to_int() - '0'.to_int())
        }
        i = i + 1
      }
      if !exp_digits || i != hi {
        return None
      }
      let mut base = int_part + frac_part
      let mut pow = 1.0
      for _ in 0..<exp_val {
        pow = pow * 10.0
      }
      base = if exp_neg { base / pow } else { base * pow }
      let signed = if neg { -base } else { base }
      return Some(if signed == 0.0 { 0.0 } else { signed })
    } else {
      return None
    }
  }
  if !has_digit {
    return None
  }
  let res = int_part + frac_part
  let signed = if neg { -res } else { res }
  Some(if signed == 0.0 { 0.0 } else { signed })
}

///|
/// Naive UI-inspired numeric input (`n-input-number`) with editable text input,
/// keyboard `ArrowUp`/`ArrowDown` stepping, `Right`/`Both` inline button placements,
/// `Small`/`Medium`/`Large` sizes, `Default`/`Warning`/`Error` validation status,
/// fixed decimal `precision`, `clearable`, `disabled`, `read_only`, `loading`,
/// `prefix`/`suffix` slots, custom `validator`, and custom `parse`/`format` hooks.
pub fn number_input(
  value : @ui_reactive.Signal[Double],
  min~ : Double = -1000000.0,
  max~ : Double = 1000000.0,
  step~ : Double = 1.0,
  size~ : NumberInputSize = NumberInputSize::Medium,
  status~ : NumberInputStatus = NumberInputStatus::Default,
  button_placement~ : NumberInputButtonPlacement = NumberInputButtonPlacement::Right,
  show_button~ : Bool = true,
  placeholder~ : String = "",
  precision? : Int32,
  clearable~ : Bool = false,
  nullable~ : Bool = false,
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  loading~ : Bool = false,
  loading_signal? : @ui_reactive.Signal[Bool],
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(180.0),
  prefix? : () -> @ui_dsl.Node,
  suffix? : () -> @ui_dsl.Node,
  validator? : (Double) -> Bool,
  parse? : (String) -> Double?,
  format? : (Double) -> String,
  on_clear? : () -> Unit,
  test_id? : String,
  on_change~ : (Double) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let form_ctx = @ui_dsl.use_form_control_context()
  let disabled = match form_ctx {
    Some(ctx) => disabled || ctx.disabled
    None => disabled
  }
  let resolved_status = fn() -> NumberInputStatus {
    match status {
      NumberInputStatus::Default =>
        match form_ctx {
          Some(ctx) =>
            match (ctx.status)() {
              @ui_dsl.FormStatus::Error => NumberInputStatus::Error
              @ui_dsl.FormStatus::Warning => NumberInputStatus::Warning
              @ui_dsl.FormStatus::Default => NumberInputStatus::Default
            }
          None => NumberInputStatus::Default
        }
      explicit => explicit
    }
  }
  let base_id = match test_id {
    Some(tid) => tid
    None => "number-input"
  }
  let (box_h, font_size, pad_x, btn_w, icon_sz) : (
    Float,
    Float,
    Float,
    Float,
    Float,
  ) = match size {
    Tiny => (22.0, 11.5, 6.0, 18.0, 11.5)
    Small => (28.0, 12.5, 8.0, 22.0, 13.0)
    Medium => (34.0, 14.0, 10.0, 26.0, 14.0)
    Large => (40.0, 15.0, 12.0, 30.0, 15.5)
  }
  let text_align = match button_placement {
    Both => @ui_protocol.TextAlign::Center
    Right => @ui_protocol.TextAlign::Left
  }
  let round_for_cfg = fn(v : Double) -> Double {
    match precision {
      Some(p) => num_round_precision(v, p)
      None => num_clean_float(v)
    }
  }
  let clamp_and_round = fn(v : Double) -> Double {
    let clamped = if v < min { min } else if v > max { max } else { v }
    round_for_cfg(clamped)
  }
  let format_val = fn(v : Double) -> String {
    let rounded = round_for_cfg(v)
    match format {
      Some(f) => f(rounded)
      None =>
        match precision {
          Some(p) => num_format_fixed(rounded, p)
          None => num_format_default(rounded)
        }
    }
  }
  let parse_raw = fn(s : String) -> Double? {
    match parse {
      Some(p) => p(s)
      None => num_parse_strict(s)
    }
  }
  let passes_validator = fn(v : Double) -> Bool {
    if v < min || v > max {
      return false
    }
    match validator {
      Some(vf) => vf(v)
      None => true
    }
  }

  let init_str = format_val(value.peek())
  let editor = TextEditState::new(initial=init_str, multiline=false)
  let editing = @ui_reactive.use_signal(false)
  let draft = @ui_reactive.use_signal(init_str)
  let invalid_draft = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let clear_hovered = @ui_reactive.use_signal(false)
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let t0 = @ui_dsl.use_theme_peek()
  let input_cursor = if disabled {
    @ui_protocol.CursorIcon::NotAllowed
  } else {
    @ui_protocol.CursorIcon::Text
  }
  let input_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )

  let update_draft_validity = fn(text_s : String) -> Unit {
    if text_s.length() == 0 {
      invalid_draft.set(false)
      return
    }
    match parse_raw(text_s) {
      Some(parsed) => {
        let rounded = round_for_cfg(parsed)
        invalid_draft.set(!passes_validator(rounded))
      }
      None => invalid_draft.set(true)
    }
  }

  let cleared_empty = @ui_reactive.use_signal(false)
  let commit_value = fn(candidate : Double, do_clamp : Bool) -> Bool {
    let target = if do_clamp {
      clamp_and_round(candidate)
    } else {
      round_for_cfg(candidate)
    }
    if !passes_validator(target) {
      return false
    }
    let prev = value.peek()
    let formatted = format_val(target)
    cleared_empty.set(false)
    value.set(target)
    editing.set(false)
    draft.set(formatted)
    invalid_draft.set(false)
    editor.sync_external(formatted)
    if target != prev {
      on_change(target)
    }
    true
  }

  let revert_draft = fn() -> Unit {
    if nullable && cleared_empty.peek() {
      editing.set(false)
      draft.set("")
      invalid_draft.set(false)
      editor.sync_external("")
    } else {
      let formatted = format_val(value.peek())
      editing.set(false)
      draft.set(formatted)
      invalid_draft.set(false)
      editor.sync_external(formatted)
    }
  }

  let commit_draft = fn() -> Unit {
    if !editing.peek() {
      if nullable && cleared_empty.peek() {
        draft.set("")
        invalid_draft.set(false)
        editor.sync_external("")
      } else {
        let formatted = format_val(value.peek())
        draft.set(formatted)
        invalid_draft.set(false)
        editor.sync_external(formatted)
      }
      return
    }
    let raw_s = draft.peek()
    if nullable && raw_s.trim().length() == 0 {
      cleared_empty.set(true)
      editing.set(false)
      draft.set("")
      invalid_draft.set(false)
      editor.sync_external("")
      if on_clear is Some(cb) {
        cb()
      }
      return
    }
    match parse_raw(raw_s) {
      Some(parsed) => if !commit_value(parsed, true) { revert_draft() }
      None => revert_draft()
    }
  }

  let step_by = fn(delta : Double) -> Unit {
    if disabled || read_only {
      return
    }
    let base = if editing.peek() {
      match parse_raw(draft.peek()) {
        Some(p) => p
        None => value.peek()
      }
    } else if nullable && cleared_empty.peek() {
      if 0.0 >= min && 0.0 <= max {
        0.0
      } else {
        min
      }
    } else {
      value.peek()
    }
    let candidate = clamp_and_round(base + delta)
    if !commit_value(candidate, true) {
      // Validator rejected the target value; keep existing valid value intact.
      ()
    }
  }

  let clear_value = fn() -> Unit {
    if disabled || read_only {
      return
    }
    if nullable {
      cleared_empty.set(true)
      editing.set(false)
      draft.set("")
      invalid_draft.set(false)
      editor.sync_external("")
      if on_clear is Some(cb) {
        cb()
      }
      return
    }
    let reset_target = if 0.0 >= min && 0.0 <= max {
      clamp_and_round(0.0)
    } else {
      clamp_and_round(min)
    }
    if passes_validator(reset_target) {
      let _ = commit_value(reset_target, true)
      if on_clear is Some(cb) {
        cb()
      }
    } else {
      revert_draft()
    }
  }

  let text_node = @ui_dsl.text_dyn(
    fn() {
      let is_ed = editing.get()
      let is_clr = nullable && cleared_empty.get()
      let cur_text = if is_ed {
        draft.get()
      } else if is_clr {
        editor.sync_external("")
        ""
      } else {
        let f = format_val(value.get())
        editor.sync_external(f)
        f
      }
      if container_id.val is Some(cid) {
        let is_inv = resolved_status() == NumberInputStatus::Error ||
          invalid_draft.get()
        let mut st = @ui_protocol.A11Y_STATE_FOCUSABLE
        if disabled {
          st = st | @ui_protocol.A11Y_STATE_DISABLED
        }
        if read_only {
          st = st | @ui_protocol.A11Y_STATE_READ_ONLY
        }
        if is_inv {
          st = st | @ui_protocol.A11Y_STATE_INVALID
        }
        @ui_protocol.emit_set_semantics(cid, {
          ..@ui_protocol.A11yProps::empty(),
          value: Some(cur_text),
          state_bits: Some(st),
        })
      }
      if cur_text.length() == 0 {
        placeholder
      } else {
        cur_text
      }
    },
    size=font_size,
    color=if init_str.length() == 0 { t0.text_muted } else { t0.text_primary },
    align=text_align,
    overflow=@ui_protocol.TextOverflow::Clip,
    cursor=input_cursor,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(text_node, fn() {
    let t = @ui_dsl.use_theme()
    let is_empty = if editing.get() {
      draft.get().length() == 0
    } else if nullable && cleared_empty.get() {
      true
    } else {
      format_val(value.get()).length() == 0
    }
    {
      font_size,
      weight: @ui_protocol.FontWeight::Regular,
      color: if disabled {
        t.text_muted
      } else if is_empty {
        t.text_muted
      } else {
        t.text_primary
      },
      align: text_align,
      monospace: false,
    }
  })

  let sync_selection = fn() {
    let (sel_lo, sel_hi) = editor.selection_range()
    @ui_protocol.emit_set_text_selection(
      text_node.id(),
      editor.caret(),
      sel_lo,
      sel_hi,
    )
  }
  sync_selection()

  let text_viewport = @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    height=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Center,
    justify=match button_placement {
      Both => @ui_protocol.Justify::Center
      Right => @ui_protocol.Justify::Start
    },
    children=[text_node],
  )

  let make_step_btn = fn(
    glyph_str : String,
    a11y_label : String,
    tid : String,
    is_at_limit : () -> Bool,
    on_press : () -> Unit,
  ) -> @ui_dsl.Node {
    let btn_hov = @ui_reactive.use_signal(false)
    let is_btn_disabled = fn() -> Bool {
      disabled || read_only || is_at_limit()
    }
    let glyph = @ui_dsl.text(
      glyph_str,
      size=icon_sz,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_secondary,
      align=@ui_protocol.TextAlign::Center,
      animate=input_transition,
    )
    @ui_dsl.bind_text_style(glyph, fn() {
      let t = @ui_dsl.use_theme()
      let dis = is_btn_disabled()
      let col = if dis {
        t.text_muted
      } else if btn_hov.get() {
        t.accent_primary
      } else {
        t.text_secondary
      }
      {
        font_size: icon_sz,
        weight: @ui_protocol.FontWeight::Medium,
        color: col,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let btn_box = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(btn_w),
        @ui_dsl.h(box_h - (6.0 : Float)),
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.radius(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if !is_btn_disabled() && btn_hov.get() {
            widget_color_alpha(t.accent_primary, 0.10)
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          }
        }),
        @ui_dsl.opacity_dyn(fn() {
          if is_btn_disabled() {
            (0.38 : Float)
          } else {
            (1.0 : Float)
          }
        }),
        @ui_dsl.animate(input_transition),
      ]),
      test_id=tid,
      children=[glyph],
    )
    let handled_on_down : Ref[Bool] = Ref(false)
    let btn = @ui_base.headless_button(btn_box, a11y_label, disabled~, on_press=fn() {
      if handled_on_down.val {
        handled_on_down.val = false
        return
      }
      if !@ui_reactive.untracked(is_btn_disabled) {
        on_press()
      }
    })
    let _ = @ui_reactive.use_effect(fn() {
      let dis = is_btn_disabled()
      @ui_protocol.emit_set_visual(btn_box.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        cursor: Some(
          if dis {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
      })
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if dis {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      @ui_protocol.emit_set_semantics(btn_box.id(), {
        role: Some(@ui_protocol.A11yRole::Button),
        label: Some(a11y_label),
        value: None,
        description: None,
        state_bits: Some(bits),
      })
    })
    let holding : Ref[Bool] = Ref(false)
    let hold_elapsed : Ref[Double] = Ref(0.0)
    let hold_repeating : Ref[Bool] = Ref(false)
    let stop_hold = fn() {
      if holding.val {
        holding.val = false
        hold_repeating.val = false
        hold_elapsed.val = 0.0
        @ui_protocol.end_frame_timer()
      }
    }
    @ui_dsl.on_frame_step(fn(dt_ms) {
      if !holding.val || dt_ms <= 0.0 {
        return
      }
      if @ui_reactive.untracked(is_btn_disabled) {
        stop_hold()
        return
      }
      hold_elapsed.val = hold_elapsed.val + dt_ms
      let threshold = if hold_repeating.val { 80.0 } else { 400.0 }
      if hold_elapsed.val >= threshold {
        hold_elapsed.val = hold_elapsed.val - threshold
        hold_repeating.val = true
        on_press()
      }
    })
    let hov_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => btn_hov.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => {
          btn_hov.set(false)
          stop_hold()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          button~,
          ..
        ) if button == b'\x00' =>
          if !@ui_reactive.untracked(is_btn_disabled) {
            handled_on_down.val = true
            on_press()
            if !holding.val {
              holding.val = true
              hold_repeating.val = false
              hold_elapsed.val = 0.0
              @ui_protocol.begin_frame_timer()
            }
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => stop_hold()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      btn_box.id(),
      @ui_protocol.EventKind::PointerEnter,
      hov_hid,
    )
    @ui_protocol.emit_bind_event(
      btn_box.id(),
      @ui_protocol.EventKind::PointerLeave,
      hov_hid,
    )
    @ui_protocol.emit_bind_event(
      btn_box.id(),
      @ui_protocol.EventKind::PointerDown,
      hov_hid,
    )
    @ui_protocol.emit_bind_event(
      btn_box.id(),
      @ui_protocol.EventKind::PointerUp,
      hov_hid,
    )
    @ui_reactive.on_cleanup(fn() {
      stop_hold()
      @ui_protocol.unregister_handler(hov_hid)
    })
    btn
  }

  let children : Array[@ui_dsl.Node] = []

  // Left decrement button in `Both` placement
  if show_button && button_placement == NumberInputButtonPlacement::Both {
    let dec_btn = make_step_btn(
      "−",
      "Decrease",
      "\{base_id}-dec",
      fn() { value.get() <= min },
      fn() { step_by(-step) },
    )
    children.push(dec_btn)
  }

  // Optional prefix slot
  if prefix is Some(render_prefix) {
    children.push(
      @ui_dsl.row(align=@ui_protocol.Align::Center, flex_shrink=0.0, children=[
        render_prefix(),
      ]),
    )
  }

  // Main editable input viewport
  children.push(text_viewport)

  // Optional clearable inline × button
  if clearable && !disabled && !read_only {
    // Mount whenever non-empty (not toggled by hover/focus) so moving onto `×` or
    // losing focus during `PointerDown` never unmounts/disposes the clear handler,
    // and `PointerDown` is captured directly by `input_clear_button` rather than
    // falling through to the outer input's text drag-selection handler.
    let clear_node = @ui_dsl.show(
      fn() {
        if editing.get() {
          draft.get().length() > 0
        } else if nullable && cleared_empty.get() {
          false
        } else {
          true
        }
      },
      fn() {
        input_clear_button(
          clear_hovered,
          fn() { hovered.get() || clear_hovered.get() || focused.get() },
          test_id="\{base_id}-clear",
          fn() {
            clear_value()
            editor.set_caret(0, select=false)
            sync_selection()
            if container_id.val is Some(cid) {
              @ui_protocol.request_focus(cid)
            }
          },
        )
      },
    )
    children.push(clear_node)
  }

  // Optional inline loading indicator (matches `text_input` animated spinner)
  if loading || loading_signal is Some(_) {
    children.push(
      loading_indicator_slot(
        loading,
        loading_signal,
        15.0,
        2.0,
        test_id="\{base_id}-loading",
      ),
    )
  }

  // Optional suffix slot
  if suffix is Some(render_suffix) {
    children.push(
      @ui_dsl.row(align=@ui_protocol.Align::Center, flex_shrink=0.0, children=[
        render_suffix(),
      ]),
    )
  }

  // Right-side buttons
  if show_button {
    match button_placement {
      Right => {
        let dec_btn = make_step_btn(
          "−",
          "Decrease",
          "\{base_id}-dec",
          fn() { value.get() <= min },
          fn() { step_by(-step) },
        )
        let inc_btn = make_step_btn(
          "+",
          "Increase",
          "\{base_id}-inc",
          fn() { value.get() >= max },
          fn() { step_by(step) },
        )
        children.push(
          @ui_dsl.row(
            gap=1.0,
            align=@ui_protocol.Align::Center,
            flex_shrink=0.0,
            children=[dec_btn, inc_btn],
          ),
        )
      }
      Both => {
        let inc_btn = make_step_btn(
          "+",
          "Increase",
          "\{base_id}-inc",
          fn() { value.get() >= max },
          fn() { step_by(step) },
        )
        children.push(inc_btn)
      }
    }
  }

  let pad_left : Float = match button_placement {
    Both if show_button => 3.0
    _ => pad_x
  }
  let pad_right : Float = if show_button { 3.0 } else { pad_x }

  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.clip_overflow(),
      @ui_dsl.cursor(input_cursor),
    ]),
    padding=@ui_protocol.Edge::only(
      top=0.0,
      bottom=0.0,
      left=pad_left,
      right=pad_right,
    ),
    gap=6.0,
    align=@ui_protocol.Align::Center,
    width~,
    height=@ui_protocol.Size::Px(box_h),
    bg=if disabled { t0.bg_surface_secondary } else { t0.bg_surface },
    radius=t0.radius_sm,
    border_width=1.0,
    border_color=match status {
      Error => t0.danger
      Warning => t0.warning
      Default => t0.border
    },
    opacity?=if disabled { Some((0.6 : Float)) } else { None },
    animate=input_transition,
    test_id?,
    children~,
  )

  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let is_focused = !disabled && focused.get()
    let is_hovered = !disabled && hovered.get()
    let eff_status = if invalid_draft.get() {
      NumberInputStatus::Error
    } else {
      resolved_status()
    }
    let border_col = if disabled {
      t.border
    } else {
      match eff_status {
        Error => t.danger
        Warning => t.warning
        Default =>
          if is_focused {
            t.border_focus
          } else if is_hovered {
            t.accent_hover
          } else {
            t.border
          }
      }
    }
    let glow_base = match eff_status {
      Error => t.danger
      Warning => t.warning
      Default => t.border_focus
    }
    let focus_shadow = t.focus_ring_shadow(is_focused, color=glow_base)
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(
        if disabled {
          t.bg_surface_secondary
        } else {
          t.bg_surface
        },
      ),
      radius: Some(t.radius_sm),
      border_width: Some((1.0 : Float)),
      border_color: Some(border_col),
      shadow: Some(focus_shadow),
      opacity: Some(if disabled { (0.6 : Float) } else { (1.0 : Float) }),
      cursor: Some(input_cursor),
      clip_overflow: Some(true),
    }
  })

  container_id.val = Some(node.id())
  let mut init_state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    init_state = init_state | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    init_state = init_state | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  if status == NumberInputStatus::Error {
    init_state = init_state | @ui_protocol.A11Y_STATE_INVALID
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::TextInput),
    label: Some(
      if placeholder.length() > 0 {
        placeholder
      } else {
        "Number input"
      },
    ),
    value: Some(init_str),
    description: None,
    state_bits: Some(init_state),
  })

  if !disabled {
    let owner_id = text_node.id().value
    let dragging : Ref[Bool] = Ref(false)
    let dragged : Ref[Bool] = Ref(false)
    let clear_selection = fn() {
      dragging.val = false
      dragged.val = false
      editor.set_caret(editor.caret(), select=false)
      sync_selection()
    }
    let sync_editor_from_state = fn() {
      let cur = if editing.peek() {
        draft.peek()
      } else {
        format_val(value.peek())
      }
      editor.sync_external(cur)
    }
    let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
      if editor.text().length() == 0 {
        return 0
      }
      let offset_x = match button_placement {
        Both if show_button => pad_left + btn_w + (6.0 : Float)
        _ => pad_left
      }
      match
        @ui_protocol.hit_test_text(
          text_node.id(),
          local_x - offset_x,
          local_y - (box_h - font_size) * (0.5 : Float),
        ) {
        Some(idx) => idx
        None =>
          editor.hit_test_approx(
            local_x,
            local_y,
            font_size,
            offset_x,
            (box_h - font_size) * (0.5 : Float),
          )
      }
    }
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      sync_editor_from_state()
      match evt {
        @ui_protocol.EventFrame::Focus(focused=is_f) => {
          focused.set(is_f)
          if !is_f {
            commit_draft()
            clear_selection()
            release_active_text_selection(owner_id)
          }
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if !read_only && editor.insert_text(content) {
            let next_s = editor.text()
            editing.set(true)
            draft.set(next_s)
            update_draft_validity(next_s)
            sync_selection()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_UP {
            step_by(step)
            sync_selection()
          } else if key_code == @ui_protocol.KEY_DOWN {
            step_by(-step)
            sync_selection()
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            revert_draft()
            clear_selection()
          } else {
            match editor.handle_key(key_code, modifiers, read_only~) {
              TextKeyAction::TextChanged => {
                let next_s = editor.text()
                editing.set(true)
                draft.set(next_s)
                update_draft_validity(next_s)
                sync_selection()
              }
              TextKeyAction::CursorMoved => {
                if editor.has_selection() {
                  claim_active_text_selection(owner_id, clear_selection)
                }
                sync_selection()
              }
              TextKeyAction::Submit => {
                commit_draft()
                sync_selection()
              }
              TextKeyAction::Ignored => ()
            }
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) => {
          @ui_protocol.request_focus(node.id())
          claim_active_text_selection(owner_id, clear_selection)
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          let pos = hit_pos(local_x, local_y)
          editor.set_caret(pos, select=shift)
          dragging.val = true
          dragged.val = false
          sync_selection()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) =>
          if dragging.val {
            let pos = hit_pos(local_x, local_y)
            if pos != editor.caret() {
              dragged.val = true
            }
            editor.set_caret(pos, select=true)
            sync_selection()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => dragging.val = false
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) =>
          if dragged.val {
            dragged.val = false
          } else {
            @ui_protocol.request_focus(node.id())
            claim_active_text_selection(owner_id, clear_selection)
            let shift = (
                modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()
              ) !=
              0
            let pos = hit_pos(local_x, local_y)
            editor.set_caret(pos, select=shift)
            sync_selection()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerMove,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::TextInput,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::ImeCommit,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      input_handler,
    )
    @ui_reactive.on_cleanup(fn() {
      release_active_text_selection(owner_id)
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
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
/// Hierarchical breadcrumb bar with hover highlight, pointer cursor on navigable ancestors,
/// bold non-clickable current leaf, optional per-item leading `icons`, global or per-item
/// custom separators (`separator` / `item_separators` / `render_separator`), and optional
/// per-item `dropdowns` submenus (Naive UI `NBreadcrumb` + `NDropdown`).
pub fn breadcrumb(
  items : Array[(String, () -> Unit)],
  separator~ : String = "/",
  item_separators~ : Array[String] = [],
  render_separator? : (Int32) -> @ui_dsl.Node,
  icons~ : Array[String] = [],
  dropdowns~ : Array[Array[MenuActionItem]] = [],
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let nodes : Array[@ui_dsl.Node] = []
  let n = items.length()
  for i in 0..<n {
    if i > 0 {
      let prev_idx = i - 1
      match render_separator {
        Some(rs) => nodes.push(rs(prev_idx))
        None => {
          let sep_str = if prev_idx < item_separators.length() &&
            !item_separators[prev_idx].is_empty() {
            item_separators[prev_idx]
          } else {
            separator
          }
          let sep = @ui_dsl.text(sep_str, size=12.0, color=t0.text_muted)
          @ui_dsl.bind_text_style(sep, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 12.0,
              weight: @ui_protocol.FontWeight::Regular,
              color: t.text_muted,
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          nodes.push(sep)
        }
      }
    }
    let item = items[i]
    let is_last = i == n - 1
    let has_dropdown = i < dropdowns.length() && !dropdowns[i].is_empty()
    let icon_prefix = if i < icons.length() && !icons[i].is_empty() {
      "\{icons[i]} "
    } else {
      ""
    }
    let suffix_caret = if has_dropdown { " ▾" } else { "" }
    let display = "\{icon_prefix}\{item.0}\{suffix_caret}"
    if is_last && !has_dropdown {
      let cur_txt = @ui_dsl.text(
        display,
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t0.text_primary,
      )
      @ui_dsl.bind_text_style(cur_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      nodes.push(cur_txt)
    } else {
      let hov = @ui_reactive.use_signal(false)
      let txt_weight = if is_last {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Regular
      }
      let txt = @ui_dsl.text(
        display,
        size=13.0,
        weight=txt_weight,
        color=if is_last { t0.text_primary } else { t0.text_secondary },
      )
      @ui_dsl.bind_text_style(txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: txt_weight,
          color: if hov.get() {
            t.accent_primary
          } else if is_last {
            t.text_primary
          } else {
            t.text_secondary
          },
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let chip = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(4.0, 2.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.animate(@ui_dsl.motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            if hov.get() {
              @ui_dsl.use_theme().bg_surface_secondary
            } else {
              @ui_protocol.Color::rgba(0, 0, 0, 0.0)
            }
          }),
        ]),
        children=[txt],
      )
      let h_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => hov.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => hov.set(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        chip.id(),
        @ui_protocol.EventKind::PointerEnter,
        h_hid,
      )
      @ui_protocol.emit_bind_event(
        chip.id(),
        @ui_protocol.EventKind::PointerLeave,
        h_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(h_hid) })
      let chip_btn = @ui_base.headless_button(chip, item.0, on_press=item.1)
      if has_dropdown {
        let idx_i = i
        let dd_items = dropdowns[i]
        let dd_tid = match test_id {
          Some(p) => Some("\{p}-dropdown-\{idx_i}")
          None => None
        }
        nodes.push(
          dropdown_menu(
            item.0,
            dd_items,
            trigger_node=chip_btn,
            trigger_mode=PopoverTrigger::Hover,
            placement=@ui_base.FloatingPlacement::BottomStart,
            test_id?=dd_tid,
          ),
        )
      } else {
        nodes.push(chip_btn)
      }
    }
  }
  @ui_dsl.row(
    gap=4.0,
    align=@ui_protocol.Align::Center,
    test_id?,
    children=nodes,
  )
}

///|
/// Compute compact Naive UI pagination slot sequence for `current` in `1..=total_pages`.
/// Negative sentinels: `-1` = fast-prev (`«`), `-2` = fast-next (`»`).
fn pagination_slots(
  current : Int32,
  total_pages : Int32,
  max_slots : Int32,
) -> Array[Int32] {
  let slots = if max_slots < 5 { 5 } else { max_slots }
  let out : Array[Int32] = []
  if total_pages <= slots {
    for p in 1..<=total_pages {
      out.push(p)
    }
    return out
  }
  out.push(1)
  let middle_budget = slots - 2
  let half = middle_budget / 2
  let mut start = current - half
  let mut end = current + (middle_budget - 1 - half)
  if start <= 2 {
    start = 2
    end = start + middle_budget - 1
  } else if end >= total_pages - 1 {
    end = total_pages - 1
    start = end - middle_budget + 1
  }
  if start > 2 {
    out.push(-1)
    start = start + 1
  }
  if end < total_pages - 1 {
    end = end - 1
  }
  for p in start..<=end {
    if p > 1 && p < total_pages {
      out.push(p)
    }
  }
  if end < total_pages - 1 {
    out.push(-2)
  }
  out.push(total_pages)
  out
}

///|
/// Reorderable section identifier for `pagination(..., display_order=...)` (Naive UI `display-order`).
#derive(Eq, Debug)
pub(all) enum PaginationSection {
  Pages
  SizePicker
  QuickJumper
}

///|
/// Full Naive UI-aligned page navigator (`n-pagination`) with numbered page buttons,
/// ellipsis fast-jump (`«`/`»`), `size` (`Small`/`Medium`/`Large`), reactive `item_count` +
/// `page_size` + `page_sizes` (`show_size_picker`), `show_quick_jumper`, `display_order`,
/// custom `prefix`/`suffix`/`prev_node`/`next_node` slots, `page_slot` count, `simple`
/// editable page jumper mode, and disabled state.
pub fn pagination(
  page : @ui_reactive.Signal[Int32],
  total_pages : Int32,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  page_size? : @ui_reactive.Signal[Int32],
  page_sizes~ : Array[Int32] = [],
  show_size_picker~ : Bool = false,
  on_page_size_change~ : (Int32) -> Unit = fn(_) {  },
  show_quick_jumper~ : Bool = false,
  item_count? : Int32,
  page_slot~ : Int32 = 9,
  display_order~ : Array[PaginationSection] = [
    PaginationSection::Pages,
    PaginationSection::SizePicker,
    PaginationSection::QuickJumper,
  ],
  prefix? : (Int32, Int32, Int32, Int32) -> @ui_dsl.Node,
  suffix? : (Int32, Int32, Int32, Int32) -> @ui_dsl.Node,
  prev_node? : () -> @ui_dsl.Node,
  next_node? : () -> @ui_dsl.Node,
  disabled~ : Bool = false,
  simple~ : Bool = false,
  test_id? : String,
  on_change~ : (Int32) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let eff_page_sizes = if !page_sizes.is_empty() {
    page_sizes
  } else if show_size_picker {
    [10, 20, 30, 40]
  } else {
    []
  }
  let ps_sig = match page_size {
    Some(s) => s
    None =>
      @ui_reactive.use_signal(
        if !eff_page_sizes.is_empty() {
          eff_page_sizes[0]
        } else {
          10
        },
      )
  }
  let effective_total_pages_get = fn() -> Int32 {
    match item_count {
      Some(ic) if ic >= 0 &&
        (show_size_picker || !eff_page_sizes.is_empty() || total_pages <= 1) => {
        let ps = if ps_sig.get() > 0 { ps_sig.get() } else { 10 }
        let calc = (ic + ps - 1) / ps
        if calc < 1 {
          1
        } else {
          calc
        }
      }
      _ => if total_pages < 1 { 1 } else { total_pages }
    }
  }
  let effective_total_pages_peek = fn() -> Int32 {
    @ui_reactive.untracked(effective_total_pages_get)
  }
  let (btn_dim, btn_font, btn_pad_h, jumper_size, picker_size) : (
    Float,
    Float,
    Float,
    InputSize,
    @ui_dsl.ControlSize,
  ) = match size {
    Tiny | Small =>
      (26.0, 12.0, 6.0, InputSize::Small, @ui_dsl.ControlSize::Small)
    Medium => (30.0, 13.5, 7.0, InputSize::Small, @ui_dsl.ControlSize::Small)
    Large => (34.0, 14.5, 9.0, InputSize::Medium, @ui_dsl.ControlSize::Medium)
  }
  let base_id = match test_id {
    Some(tid) => tid
    None => "pagination"
  }
  let clamp_page = fn(p : Int32, hi : Int32) -> Int32 {
    if p < 1 {
      1
    } else if p > hi {
      hi
    } else {
      p
    }
  }
  let go_to = fn(target : Int32) {
    if disabled {
      return
    }
    let next = clamp_page(target, effective_total_pages_peek())
    if next != page.peek() {
      page.set(next)
      on_change(next)
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let make_page_btn = fn(
    text_label : String,
    a11y_label : String,
    tid : String,
    custom_child : (() -> @ui_dsl.Node)?,
    is_active : () -> Bool,
    is_disabled : () -> Bool,
    on_press : () -> Unit,
  ) -> @ui_dsl.Node {
    let hov = @ui_reactive.use_signal(false)
    let inner : @ui_dsl.Node = match custom_child {
      Some(render_c) => render_c()
      None => {
        let lbl = @ui_dsl.text(
          text_label,
          size=btn_font,
          weight=@ui_protocol.FontWeight::Regular,
          color=t0.text_primary,
          align=@ui_protocol.TextAlign::Center,
          animate=@ui_dsl.theme_transition(),
        )
        @ui_dsl.bind_text_style(lbl, fn() {
          let t = @ui_dsl.use_theme()
          let act = is_active()
          let is_h = hov.get() && !is_disabled()
          {
            font_size: btn_font,
            weight: if act {
              @ui_protocol.FontWeight::Medium
            } else {
              @ui_protocol.FontWeight::Regular
            },
            color: if act || is_h {
              t.accent_primary
            } else {
              t.text_primary
            },
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        lbl
      }
    }
    let box = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.min_width(@ui_protocol.Size::Px(btn_dim)),
        @ui_dsl.height(@ui_protocol.Size::Px(btn_dim)),
        @ui_dsl.pad_xy(btn_pad_h, 0.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_active() {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          } else if hov.get() && !is_disabled() {
            t.bg_surface_secondary
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          }
        }),
        @ui_dsl.border_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_active() {
            ((1.0 : Float), t.accent_primary)
          } else if hov.get() && !is_disabled() {
            ((1.0 : Float), t.border_strong)
          } else {
            ((1.0 : Float), t.border_subtle)
          }
        }),
        @ui_dsl.opacity_dyn(fn() {
          if is_disabled() {
            (0.42 : Float)
          } else {
            (1.0 : Float)
          }
        }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      test_id=tid,
      children=[inner],
    )
    let h_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hov.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hov.set(false)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      box.id(),
      @ui_protocol.EventKind::PointerEnter,
      h_hid,
    )
    @ui_protocol.emit_bind_event(
      box.id(),
      @ui_protocol.EventKind::PointerLeave,
      h_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(h_hid) })
    let btn = @ui_base.headless_button(box, a11y_label, disabled~, on_press=fn() {
      if !@ui_reactive.untracked(is_disabled) {
        on_press()
      }
    })
    let _ = @ui_reactive.use_effect(fn() {
      let dis = is_disabled()
      @ui_protocol.emit_set_visual(box.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        cursor: Some(
          if dis {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
      })
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if dis {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      @ui_protocol.emit_set_semantics(btn.id(), {
        role: Some(@ui_protocol.A11yRole::Button),
        label: Some(a11y_label),
        value: None,
        description: None,
        state_bits: Some(bits),
      })
    })
    btn
  }
  let parse_int = fn(s : String) -> Int32? {
    let t = s.trim()
    if t.length() == 0 {
      return None
    }
    let mut acc = 0
    for ch in t {
      if ch < '0' || ch > '9' {
        return None
      }
      if acc >= 100000000 {
        return Some(effective_total_pages_peek())
      }
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
    }
    Some(acc)
  }
  let row_children : Array[@ui_dsl.Node] = []
  match prefix {
    Some(pf) =>
      row_children.push(
        pf(
          page.peek(),
          ps_sig.peek(),
          item_count.unwrap_or(0),
          effective_total_pages_peek(),
        ),
      )
    None =>
      if item_count is Some(total_items) {
        let total_txt = @ui_dsl.text(
          "Total \{total_items}",
          size=btn_font,
          color=t0.text_secondary,
          test_id="\{base_id}-total",
        )
        @ui_dsl.bind_text_style(total_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: btn_font,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_secondary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        row_children.push(total_txt)
      }
  }
  let build_pages_section = fn() -> @ui_dsl.Node {
    let sec_kids : Array[@ui_dsl.Node] = []
    let prev_btn = make_page_btn(
      "‹",
      "Prev",
      "\{base_id}-prev",
      prev_node,
      fn() { false },
      fn() { disabled || page.get() <= 1 },
      fn() { go_to(page.peek() - 1) },
    )
    sec_kids.push(prev_btn)
    if simple {
      let simple_input_val = @ui_reactive.use_signal("\{page.peek()}")
      let _ = @ui_reactive.use_effect(fn() {
        let s = "\{page.get()}"
        if simple_input_val.peek() != s {
          simple_input_val.set(s)
        }
      })
      let slash_txt = @ui_dsl.text_dyn(
        fn() { "/ \{effective_total_pages_get()}" },
        size=btn_font,
        color=t0.text_secondary,
        align=@ui_protocol.TextAlign::Center,
      )
      sec_kids.push(
        @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
          text_input(
            simple_input_val,
            size=jumper_size,
            disabled~,
            width=@ui_protocol.Size::Px(48.0),
            test_id="\{base_id}-simple-input",
            on_submit=fn(raw) {
              if parse_int(raw) is Some(target) {
                go_to(target)
              } else {
                simple_input_val.set("\{page.peek()}")
              }
            },
          ),
          slash_txt,
        ]),
      )
    } else {
      let page_nums = @ui_dsl.for_each(
        fn() {
          let tot = effective_total_pages_get()
          pagination_slots(clamp_page(page.get(), tot), tot, page_slot)
        },
        key=fn(slot) { slot },
        direction=@ui_protocol.Direction::Row,
        gap=4.0,
        fn(slot) {
          if slot == -1 {
            make_page_btn(
              "•••",
              "Previous 5 pages",
              "\{base_id}-fast-prev",
              None,
              fn() { false },
              fn() { disabled },
              fn() { go_to(page.peek() - 5) },
            )
          } else if slot == -2 {
            make_page_btn(
              "•••",
              "Next 5 pages",
              "\{base_id}-fast-next",
              None,
              fn() { false },
              fn() { disabled },
              fn() { go_to(page.peek() + 5) },
            )
          } else {
            make_page_btn(
              "\{slot}",
              "Page \{slot}",
              "\{base_id}-page-\{slot}",
              None,
              fn() { page.get() == slot },
              fn() { disabled },
              fn() { go_to(slot) },
            )
          }
        },
      )
      sec_kids.push(page_nums)
    }
    let next_btn = make_page_btn(
      "›",
      "Next",
      "\{base_id}-next",
      next_node,
      fn() { false },
      fn() { disabled || page.get() >= effective_total_pages_get() },
      fn() { go_to(page.peek() + 1) },
    )
    sec_kids.push(next_btn)
    @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=sec_kids)
  }
  for sec in display_order {
    match sec {
      PaginationSection::Pages => row_children.push(build_pages_section())
      PaginationSection::SizePicker =>
        if !eff_page_sizes.is_empty() {
          let ps_str = @ui_reactive.use_signal("\{ps_sig.peek()}")
          let _ = @ui_reactive.use_effect(fn() {
            let next_s = "\{ps_sig.get()}"
            if ps_str.peek() != next_s {
              ps_str.set(next_s)
            }
          })
          let opts : Array[(String, String)] = []
          for sz in eff_page_sizes {
            opts.push(("\{sz}", "\{sz} / page"))
          }
          let picker_node = select(
            ps_str,
            opts,
            size=picker_size,
            width=112.0,
            disabled~,
            test_id="\{base_id}-size-picker",
            on_change=fn(raw) {
              for sz in eff_page_sizes {
                if "\{sz}" == raw {
                  ps_sig.set(sz)
                  on_page_size_change(sz)
                  let new_tot = effective_total_pages_peek()
                  if page.peek() > new_tot {
                    page.set(new_tot)
                    on_change(new_tot)
                  }
                  break
                }
              }
            },
          )
          @ui_protocol.emit_set_layout(picker_node.id(), {
            ..@ui_protocol.LayoutStyle::empty(),
            height: Some(@ui_protocol.Size::Px(btn_dim)),
          })
          row_children.push(picker_node)
        }
      PaginationSection::QuickJumper =>
        if show_quick_jumper {
          let jump_text = @ui_reactive.use_signal("")
          let goto_lbl = @ui_dsl.text(
            "Go to",
            size=btn_font - (0.5 : Float),
            color=t0.text_secondary,
          )
          @ui_dsl.bind_text_style(goto_lbl, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: btn_font - (0.5 : Float),
              weight: @ui_protocol.FontWeight::Regular,
              color: t.text_secondary,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          let jumper_input = text_input(
            jump_text,
            placeholder="Page",
            size=jumper_size,
            disabled~,
            width=@ui_protocol.Size::Px(64.0),
            test_id="\{base_id}-jumper",
            on_submit=fn(raw) {
              if parse_int(raw) is Some(target) {
                go_to(target)
                jump_text.set("")
              }
            },
          )
          @ui_protocol.emit_set_layout(jumper_input.id(), {
            ..@ui_protocol.LayoutStyle::empty(),
            height: Some(@ui_protocol.Size::Px(btn_dim)),
          })
          row_children.push(
            @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
              goto_lbl, jumper_input,
            ]),
          )
        }
    }
  }
  if suffix is Some(sf) {
    row_children.push(
      sf(
        page.peek(),
        ps_sig.peek(),
        item_count.unwrap_or(0),
        effective_total_pages_peek(),
      ),
    )
  }
  @ui_dsl.row(
    gap=8.0,
    cross_gap=6.0,
    align=@ui_protocol.Align::Center,
    flex_wrap=@ui_protocol.FlexWrap::Wrap,
    test_id?,
    children=row_children,
  )
}

///|
fn skeleton_blend_channel(a : Byte, b : Byte, ratio : Double) -> Byte {
  let av = a.to_int().to_double()
  let bv = b.to_int().to_double()
  let v = (av + (bv - av) * ratio + 0.5).floor().to_int()
  if v <= 0 {
    b'\x00'
  } else if v >= 255 {
    b'\xFF'
  } else {
    v.to_byte()
  }
}

///|
fn skeleton_blend_color(
  a : @ui_protocol.Color,
  b : @ui_protocol.Color,
  ratio : Double,
) -> @ui_protocol.Color {
  {
    r: skeleton_blend_channel(a.r, b.r, ratio),
    g: skeleton_blend_channel(a.g, b.g, ratio),
    b: skeleton_blend_channel(a.b, b.b, ratio),
    a: skeleton_blend_channel(a.a, b.a, ratio),
  }
}

///|
fn skeleton_pulse_colors(
  t : @ui_dsl.ThemeTokens,
) -> (@ui_protocol.Color, @ui_protocol.Color) {
  let is_dark = t.bg_canvas.r.to_int() +
    t.bg_canvas.g.to_int() +
    t.bg_canvas.b.to_int() <
    384
  if is_dark {
    (
      skeleton_blend_color(t.bg_surface_secondary, t.bg_canvas, 0.22),
      skeleton_blend_color(t.bg_surface_secondary, t.text_primary, 0.16),
    )
  } else {
    (
      skeleton_blend_color(t.bg_surface_secondary, t.border, 0.15),
      skeleton_blend_color(t.bg_surface_secondary, t.text_primary, 0.14),
    )
  }
}

///|
/// Naive UI-inspired skeleton loading placeholder (`n-skeleton`) with smooth 120Hz
/// render-thread pulse animation (zero Signal timers), `circle` / `round` / `sharp`
/// shape presets, `text` line mode, and `repeat` stacked rows.
pub fn skeleton(
  width? : @ui_protocol.Size,
  height? : @ui_protocol.Size,
  radius~ : Float = 6.0,
  animated~ : Bool = true,
  circle~ : Bool = false,
  round~ : Bool = false,
  sharp~ : Bool = false,
  repeat~ : Int32 = 1,
  text~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let eff_radius : Float = if circle || round {
    9999.0
  } else if sharp {
    0.0
  } else {
    radius
  }
  let eff_height : @ui_protocol.Size = match height {
    Some(h) => h
    None =>
      if circle {
        match width {
          Some(@ui_protocol.Size::Px(w)) => @ui_protocol.Size::Px(w)
          _ => @ui_protocol.Size::Px(36.0)
        }
      } else {
        @ui_protocol.Size::Px(16.0)
      }
  }
  let eff_width : @ui_protocol.Size = match width {
    Some(w) => w
    None =>
      if circle {
        match eff_height {
          @ui_protocol.Size::Px(h) => @ui_protocol.Size::Px(h)
          _ => @ui_protocol.Size::Px(36.0)
        }
      } else if text {
        @ui_protocol.Size::Fill
      } else {
        @ui_protocol.Size::Px(160.0)
      }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let theme_sig_opt = @ui_dsl.use_theme_signal()
  let pulse_half_ms = 750.0
  let pulse_tr = @ui_protocol.Transition::Tween(
    duration_ms=750.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let make_bar = fn(
    bar_w : @ui_protocol.Size,
    stagger_ms : Double,
    bar_tid : String?,
  ) -> @ui_dsl.Node {
    let (init_lo, _) = skeleton_pulse_colors(t0)
    let bar_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.pointer_events_none(),
      @ui_dsl.clip_overflow(),
    ]
    if circle {
      bar_props.push(@ui_dsl.flex_shrink(0.0))
    }
    if animated {
      bar_props.push(@ui_dsl.shimmer())
      bar_props.push(@ui_dsl.animate(pulse_tr))
    } else {
      bar_props.push(
        @ui_dsl.bg_dyn(fn() { skeleton_pulse_colors(@ui_dsl.use_theme()).0 }),
      )
      bar_props.push(@ui_dsl.animate(@ui_dsl.theme_transition()))
    }
    let bar = @ui_dsl.column(
      width=bar_w,
      height=eff_height,
      bg=init_lo,
      radius=eff_radius,
      style=@ui_dsl.Style::of(bar_props),
      test_id?=bar_tid,
      children=[],
    )
    if animated {
      let bright : Ref[Bool] = Ref(false)
      let elapsed : Ref[Double] = Ref(pulse_half_ms - stagger_ms)
      let _ = @ui_reactive.use_effect(fn() {
        let t = @ui_dsl.use_theme()
        let (lo, hi) = skeleton_pulse_colors(t)
        @ui_protocol.emit_set_visual(bar.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(if bright.val { hi } else { lo }),
        })
      })
      @ui_protocol.begin_frame_timer()
      @ui_reactive.on_cleanup(fn() { @ui_protocol.end_frame_timer() })
      @ui_dsl.on_frame_step(fn(dt_ms) {
        if dt_ms <= 0.0 {
          return
        }
        elapsed.val = elapsed.val + dt_ms
        if elapsed.val >= pulse_half_ms {
          let cycles = (elapsed.val / pulse_half_ms).floor()
          elapsed.val = elapsed.val - cycles * pulse_half_ms
          bright.val = !bright.val
          let t = match theme_sig_opt {
            Some(sig) => sig.peek()
            None => t0
          }
          let (lo, hi) = skeleton_pulse_colors(t)
          @ui_protocol.emit_set_visual(bar.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(if bright.val { hi } else { lo }),
          })
        }
      })
    }
    bar
  }
  let count = if repeat < 1 { 1 } else { repeat }
  if count == 1 {
    return make_bar(eff_width, 0.0, test_id)
  }
  let rows : Array[@ui_dsl.Node] = []
  for i in 0..<count {
    let is_last_text = text && i == count - 1
    let line_tid = match test_id {
      Some(prefix) => Some("\{prefix}-line-\{i}")
      None => None
    }
    let stagger = Float::from_int(i % 4).to_double() * 120.0
    if is_last_text {
      match eff_width {
        @ui_protocol.Size::Px(px_w) =>
          rows.push(
            make_bar(
              @ui_protocol.Size::Px(px_w * (0.65 : Float)),
              stagger,
              line_tid,
            ),
          )
        _ => {
          let bar = make_bar(@ui_protocol.Size::Fill, stagger, line_tid)
          rows.push(
            @ui_dsl.row(width=@ui_protocol.Size::Fill, children=[
              @ui_dsl.row(flex_grow=6.0, min_width=@ui_protocol.Size::Px(0.0), children=[
                bar,
              ]),
              @ui_dsl.row(flex_grow=4.0, min_width=@ui_protocol.Size::Px(0.0), children=[]),
            ]),
          )
        }
      }
    } else {
      rows.push(make_bar(eff_width, stagger, line_tid))
    }
  }
  @ui_dsl.column(width=eff_width, gap=8.0, test_id?, children=rows)
}
