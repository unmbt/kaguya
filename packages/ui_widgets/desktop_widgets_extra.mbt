///|
/// Phase 19: High-frequency desktop productivity widgets with 120Hz Naive-UI-inspired
/// render-thread motion presets (`fade-in-scale-up`, `fade-in-height-expand`, `fade-down`,
/// `icon-switch`, spring micro-feedback), full Run-Once compliance, and dual light/dark theming.

///|
/// Naive UI `fade-in-scale-up` (200ms EaseOut) for popovers, menus, color pickers, and badges.
pub fn motion_fade_in_scale_up() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
}

///|
/// Naive UI `fade-in-height-expand` / `fade-in-width-expand` (300ms EaseInOut) for
/// collapsible sidebars, tree branches, and alert dismissal.
pub fn motion_height_expand() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=300.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
}

///|
/// Naive UI `fade-down` (260ms EaseOut) for dropdowns, result views, empty states, and timelines.
pub fn motion_fade_down() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=260.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
}

///|
/// Naive UI `icon-switch` (240ms EaseInOut) for chevron rotation, step indicators, and toggles.
pub fn motion_icon_switch() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=240.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
}

///|
/// Naive UI universal 300ms surface/border/color transition.
pub fn motion_color_transition() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=300.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
}

///|
/// Crisp spring micro-interaction preset (220ms, light bounce) for active pills, swatches, and OTP cells.
pub fn motion_spring_pop() -> @ui_protocol.Transition {
  @ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.18)
}

///|
fn color_with_alpha(c : @ui_protocol.Color, alpha : Byte) -> @ui_protocol.Color {
  { ..c, a: alpha, }
}

///|
fn transparent_color() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
}

///|
// ============================================================================
// Group 1: Desktop Workspace Skeleton (sidebar, toolbar, status_bar, menubar, steps)
// ============================================================================

///|
/// Navigation entry rendered inside `sidebar`.
#derive(Eq, Debug)
pub(all) struct SidebarItem {
  id : String
  label : String
  icon : String
  badge : String
  section : String
}

///|
/// Construct a `SidebarItem`.
pub fn SidebarItem::new(
  id~ : String,
  label~ : String,
  icon~ : String = "•",
  badge~ : String = "",
  section~ : String = "",
) -> SidebarItem {
  { id, label, icon, badge, section, }
}

///|
/// Collapsible desktop sidebar navigation with grouped section titles, icon/label layout,
/// active pill highlight, and 120Hz width-collapse transition (`motion_height_expand`).
pub fn sidebar(
  active_id : @ui_reactive.Signal[String],
  items : Array[SidebarItem],
  collapsed? : @ui_reactive.Signal[Bool],
  width~ : Float = 220.0,
  collapsed_width~ : Float = 60.0,
  header? : () -> @ui_dsl.Node,
  footer? : () -> @ui_dsl.Node,
  on_select? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let is_collapsed = match collapsed {
    Some(sig) => sig
    None => @ui_reactive.use_signal(false)
  }
  let body_children : Array[@ui_dsl.Node] = []
  if header is Some(render_header) {
    body_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(8.0, 8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[render_header()],
      ),
    )
  }
  let mut last_section = ""
  for item in items {
    if !item.section.is_empty() && item.section != last_section {
      last_section = item.section
      let sec_title = item.section
      body_children.push(
        @ui_dsl.show(
          fn() { !is_collapsed.get() },
          exit_transition=motion_fade_in_scale_up(),
          fn() {
            let sec_node = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_edge(
                  @ui_protocol.Edge::only(
                    top=10.0,
                    right=10.0,
                    bottom=4.0,
                    left=10.0,
                  ),
                ),
              ]),
              children=[
                @ui_dsl.text(
                  sec_title,
                  size=11.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_dsl.use_theme_peek().text_muted,
                ),
              ],
            )
            @ui_dsl.animate_enter(
              sec_node,
              from_opacity=0.0,
              from_ty=-3.0,
              transition=motion_fade_in_scale_up(),
            )
            sec_node
          },
        ),
      )
    }
    let item_id = item.id
    let item_label = item.label
    let item_icon = item.icon
    let item_badge = item.badge
    let is_active = fn() { active_id.get() == item_id }
    let indicator = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(3.0),
        @ui_dsl.h(16.0),
        @ui_dsl.radius(2.0),
        @ui_dsl.animate(motion_spring_pop()),
        @ui_dsl.bg_dyn(fn() {
          if is_active() {
            @ui_dsl.use_theme().accent_primary
          } else {
            transparent_color()
          }
        }),
        @ui_dsl.transform_dyn(fn() {
          if is_active() {
            @ui_protocol.Transform2D::scale(1.0, 1.0)
          } else {
            @ui_protocol.Transform2D::scale(1.0, 0.25)
          }
        }),
      ]),
    )
    let row_children : Array[@ui_dsl.Node] = [
      indicator,
      @ui_dsl.text(item_icon, size=14.0, weight=@ui_protocol.FontWeight::Medium),
      @ui_dsl.show(
        fn() { !is_collapsed.get() },
        exit_transition=motion_fade_in_scale_up(),
        fn() {
          let lbl = @ui_dsl.text(
            item_label,
            size=13.5,
            weight=@ui_protocol.FontWeight::Medium,
          )
          @ui_dsl.bind_text_style(lbl, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 13.5,
              weight: if is_active() {
                @ui_protocol.FontWeight::SemiBold
              } else {
                @ui_protocol.FontWeight::Medium
              },
              color: if is_active() {
                t.accent_primary
              } else {
                t.text_primary
              },
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          lbl
        },
      ),
    ]
    if !item_badge.is_empty() {
      row_children.push(
        @ui_dsl.show(
          fn() { !is_collapsed.get() },
          exit_transition=@ui_protocol.Transition::Tween(
            duration_ms=140.0,
            easing=@ui_protocol.Easing::EaseOut,
          ),
          exit_opacity=0.0,
          fn() { badge(item_badge, variant=BadgeVariant::Accent) },
        ),
      )
    }
    let item_row = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_xy(8.0, 7.0),
        @ui_dsl.gap(8.0),
        @ui_dsl.radius(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.animate(motion_color_transition()),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_active() {
            color_with_alpha(t.accent_primary, b'\x22')
          } else {
            transparent_color()
          }
        }),
      ]),
      test_id="sidebar-item-\{item_id}",
      children=row_children,
    )
    let _ = @ui_base.headless_button(item_row, item_label, on_press=fn() {
      active_id.set(item_id)
      if on_select is Some(cb) {
        cb(item_id)
      }
    })
    body_children.push(item_row)
  }
  let list_col = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.gap(3.0),
      @ui_dsl.pad_xy(6.0, 6.0),
    ]),
    children=body_children,
  )
  let root_children : Array[@ui_dsl.Node] = [list_col]
  if footer is Some(render_footer) {
    root_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(8.0, 8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[render_footer()],
      ),
    )
  }
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.h_fill(),
      @ui_dsl.animate(motion_height_expand()),
      @ui_dsl.animate_layout(),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
      @ui_dsl.layout_dyn(fn() {
        let target_w = if is_collapsed.get() { collapsed_width } else { width }
        {
          ..@ui_protocol.LayoutStyle::empty(),
          direction: Some(@ui_protocol.Direction::Column),
          width: Some(@ui_protocol.Size::Px(target_w)),
          height: Some(@ui_protocol.Size::Fill),
        }
      }),
    ]),
    test_id?,
    children=root_children,
  )
}

///|
/// Desktop top toolbar container with left/center/right slots and automatic subtle dividers.
pub fn toolbar(
  left~ : Array[@ui_dsl.Node] = [],
  center~ : Array[@ui_dsl.Node] = [],
  right~ : Array[@ui_dsl.Node] = [],
  height~ : Float = 44.0,
  bordered~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
  let slots : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.gap(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      children=left,
    ),
  ]
  if !center.is_empty() {
    if !left.is_empty() {
      slots.push(divider(vertical=true, thickness=1.0))
    }
    slots.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
        ]),
        children=center,
      ),
    )
  } else {
    slots.push(@ui_dsl.row(style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.0)])))
  }
  if !right.is_empty() {
    if !center.is_empty() {
      slots.push(divider(vertical=true, thickness=1.0))
    }
    slots.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::End),
        ]),
        children=right,
      ),
    )
  }
  let props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.w_fill(),
    @ui_dsl.h(height),
    @ui_dsl.pad_xy(12.0, 6.0),
    @ui_dsl.gap(10.0),
    @ui_dsl.align(@ui_protocol.Align::Center),
    @ui_dsl.animate(motion_color_transition()),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
  ]
  if bordered {
    props.push(
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    )
  }
  @ui_dsl.row(style=@ui_dsl.Style::of(props), test_id?, children=slots)
}

///|
/// Item displayed in the left or right section of `status_bar`.
pub(all) struct StatusBarItem {
  id : String
  text : String
  accent : Bool
  on_click : (() -> Unit)?
}

///|
/// Construct a `StatusBarItem`.
pub fn StatusBarItem::new(
  id~ : String,
  text~ : String,
  accent~ : Bool = false,
  on_click? : () -> Unit,
) -> StatusBarItem {
  { id, text, accent, on_click, }
}

///|
fn render_status_bar_item(item : StatusBarItem) -> @ui_dsl.Node {
  let text_node = @ui_dsl.text(item.text, size=11.5)
  @ui_dsl.bind_text_style(text_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 11.5,
      weight: if item.accent {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Regular
      },
      color: if item.accent {
        t.accent_primary
      } else {
        t.text_secondary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let item_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(6.0, 2.0),
      @ui_dsl.radius(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.animate(motion_color_transition()),
    ]),
    test_id="status-item-\{item.id}",
    children=[text_node],
  )
  if item.on_click is Some(cb) {
    let _ = @ui_base.headless_button(item_node, item.text, on_press=cb)
  }
  item_node
}

///|
/// VS Code / Linear style fixed-height bottom status bar (default 26px) with left/right item groups.
pub fn status_bar(
  left~ : Array[StatusBarItem] = [],
  right~ : Array[StatusBarItem] = [],
  height~ : Float = 26.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let left_nodes : Array[@ui_dsl.Node] = []
  for item in left {
    left_nodes.push(render_status_bar_item(item))
  }
  let right_nodes : Array[@ui_dsl.Node] = []
  for item in right {
    right_nodes.push(render_status_bar_item(item))
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(height),
      @ui_dsl.pad_xy(10.0, 2.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children=[
      @ui_dsl.row(
        gap=4.0,
        align=@ui_protocol.Align::Center,
        children=left_nodes,
      ),
      @ui_dsl.row(
        gap=4.0,
        align=@ui_protocol.Align::Center,
        children=right_nodes,
      ),
    ],
  )
}

///|
/// Top-level menu group inside `menubar`.
pub(all) struct MenubarMenu {
  id : String
  label : String
  items : Array[MenuActionItem]
}

///|
/// Construct a `MenubarMenu`.
pub fn MenubarMenu::new(
  id~ : String,
  label~ : String,
  items : Array[MenuActionItem],
) -> MenubarMenu {
  { id, label, items, }
}

///|
/// Application top menubar composing mutually-exclusive dropdown menus with Naive UI
/// `fade-down` + `fade-in-scale-up` animations.
pub fn menubar(
  menus : Array[MenubarMenu],
  active_menu? : @ui_reactive.Signal[String],
  test_id? : String,
) -> @ui_dsl.Node {
  let active = match active_menu {
    Some(sig) => sig
    None => @ui_reactive.use_signal("")
  }
  let menu_nodes : Array[@ui_dsl.Node] = []
  for menu in menus {
    let menu_id = menu.id
    let menu_label = menu.label
    let menu_items = menu.items
    let is_open = fn() { active.get() == menu_id }
    let trigger = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(10.0, 5.0),
        @ui_dsl.radius(5.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.animate(motion_color_transition()),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_open() {
            color_with_alpha(t.accent_primary, b'\x22')
          } else {
            transparent_color()
          }
        }),
      ]),
      test_id="menubar-trigger-\{menu_id}",
      children=[
        @ui_dsl.text(
          menu_label,
          size=13.0,
          weight=@ui_protocol.FontWeight::Medium,
        ),
      ],
    )
    let _ = @ui_base.headless_button(trigger, menu_label, on_press=fn() {
      if active.peek() == menu_id {
        active.set("")
      } else {
        active.set(menu_id)
      }
    })
    let popup = @ui_dsl.show(
      is_open,
      exit_transition=motion_fade_in_scale_up(),
      exit_opacity=0.0,
      exit_ty=-4.0,
      exit_sx=0.95,
      exit_sy=0.95,
      fn() {
        let rows : Array[@ui_dsl.Node] = []
        for entry in menu_items {
          let e = entry
          let row = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 6.0),
              @ui_dsl.radius(5.0),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.animate(motion_color_transition()),
            ]),
            test_id="menubar-item-\{e.id}",
            children=[
              @ui_dsl.text(
                e.label,
                size=13.0,
                color=if e.destructive {
                  @ui_dsl.use_theme_peek().danger
                } else {
                  @ui_dsl.use_theme_peek().text_primary
                },
              ),
              @ui_dsl.show(fn() { !e.shortcut.is_empty() }, fn() {
                @ui_dsl.text(
                  e.shortcut,
                  size=11.0,
                  color=@ui_dsl.use_theme_peek().text_muted,
                )
              }),
            ],
          )
          let _ = @ui_base.headless_button(
            row,
            e.label,
            disabled=e.disabled,
            destructive=e.destructive,
            on_press=fn() {
              active.set("")
              (e.on_select)()
            },
          )
          rows.push(row)
        }
        let panel = @ui_dsl.overlay(
          position=@ui_protocol.PositionMode::Absolute,
          top=30.0,
          left=0.0,
          z_index=600,
          style=@ui_dsl.Style::of([
            @ui_dsl.w(196.0),
            @ui_dsl.pad(6.0),
            @ui_dsl.gap(2.0),
            @ui_dsl.radius(8.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border)
            }),
            @ui_dsl.shadow(
              @ui_protocol.BoxShadow::new(
                offset_y=6.0,
                blur=16.0,
                color=@ui_protocol.Color::rgba(0, 0, 0, 0.22),
              ),
            ),
          ]),
          test_id="menubar-panel-\{menu_id}",
          children=rows,
        )
        @ui_dsl.animate_enter(
          panel,
          from_opacity=0.0,
          from_ty=-4.0,
          transition=motion_fade_in_scale_up(),
        )
        panel
      },
    )
    menu_nodes.push(
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
        ]),
        children=[trigger, popup],
      ),
    )
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(34.0),
      @ui_dsl.pad_xy(8.0, 2.0),
      @ui_dsl.gap(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children=menu_nodes,
  )
}

///|
/// Semantic status of a step in `steps`.
#derive(Eq, Debug)
pub(all) enum StepStatus {
  Pending
  Active
  Done
  Error
}

///|
/// Step descriptor for `steps`.
#derive(Eq, Debug)
pub(all) struct StepItem {
  title : String
  description : String
  status : StepStatus?
}

///|
/// Construct a `StepItem`.
pub fn StepItem::new(
  title~ : String,
  description~ : String = "",
  status? : StepStatus,
) -> StepItem {
  { title, description, status, }
}

///|
/// Multi-step wizard / progress bar (`Pending` / `Active` / `Done` / `Error`) supporting
/// horizontal and vertical layouts with Naive UI `icon-switch` + spring active-step transitions.
pub fn steps(
  current : @ui_reactive.Signal[Int32],
  items : Array[StepItem],
  vertical~ : Bool = false,
  on_step_click? : (Int32) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let step_nodes : Array[@ui_dsl.Node] = []
  let total = items.length()
  for i in 0..<total {
    let idx = i
    let item = items[i]
    let resolved_status = fn() -> StepStatus {
      match item.status {
        Some(s) => s
        None => {
          let cur = current.get()
          if idx < cur {
            StepStatus::Done
          } else if idx == cur {
            StepStatus::Active
          } else {
            StepStatus::Pending
          }
        }
      }
    }
    let badge_text = @ui_dsl.text_dyn(
      fn() {
        match resolved_status() {
          Done => "✓"
          Error => "!"
          _ => "\{idx + 1}"
        }
      },
      size=12.0,
      weight=@ui_protocol.FontWeight::SemiBold,
    )
    let indicator = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(26.0),
        @ui_dsl.h(26.0),
        @ui_dsl.radius(13.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.animate(motion_icon_switch()),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          match resolved_status() {
            Active => t.accent_primary
            Done => color_with_alpha(t.success, b'\x26')
            Error => color_with_alpha(t.danger, b'\x26')
            Pending => t.bg_surface_secondary
          }
        }),
        @ui_dsl.border_dyn(fn() {
          let t = @ui_dsl.use_theme()
          match resolved_status() {
            Active => ((1.5 : Float), t.accent_primary)
            Done => ((1.5 : Float), t.success)
            Error => ((1.5 : Float), t.danger)
            Pending => ((1.0 : Float), t.border)
          }
        }),
        @ui_dsl.transform_dyn(fn() {
          match resolved_status() {
            Active => @ui_protocol.Transform2D::scale(1.08, 1.08)
            _ => @ui_protocol.Transform2D::identity()
          }
        }),
      ]),
      children=[badge_text],
    )
    let content_children : Array[@ui_dsl.Node] = [
      @ui_dsl.text(
        item.title,
        size=13.5,
        weight=@ui_protocol.FontWeight::SemiBold,
      ),
    ]
    if !item.description.is_empty() {
      content_children.push(
        @ui_dsl.text(
          item.description,
          size=12.0,
          color=@ui_dsl.use_theme_peek().text_muted,
        ),
      )
    }
    let step_card = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.gap(10.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="step-\{idx}",
      children=[indicator, @ui_dsl.column(gap=2.0, children=content_children)],
    )
    if on_step_click is Some(cb) {
      let _ = @ui_base.headless_button(step_card, item.title, on_press=fn() {
        current.set(idx)
        cb(idx)
      })
    }
    step_nodes.push(step_card)
    if idx + 1 < total {
      let connector = if vertical {
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(2.0),
            @ui_dsl.h(20.0),
            @ui_dsl.margin_xy(12.0, 2.0),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              match resolved_status() {
                Done => t.success
                Error => t.danger
                _ => t.border
              }
            }),
          ]),
        )
      } else {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.h(2.0),
            @ui_dsl.margin_xy(8.0, 0.0),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              match resolved_status() {
                Done => t.success
                Error => t.danger
                _ => t.border
              }
            }),
          ]),
        )
      }
      step_nodes.push(connector)
    }
  }
  if vertical {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(4.0)]),
      test_id?,
      children=step_nodes,
    )
  } else {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.gap(4.0),
      ]),
      test_id?,
      children=step_nodes,
    )
  }
}

///|
// ============================================================================
// Group 2: Information Display
// (avatar, empty_state, stat_card, descriptions, timeline, kbd, tree_view)
// ============================================================================

///|
/// Presence indicator status for `avatar`.
#derive(Eq, Debug)
pub(all) enum AvatarStatus {
  Online
  Offline
  Busy
  Away
}

///|
fn extract_initials(name : String) -> String {
  let trimmed = name.trim().to_owned()
  if trimmed.is_empty() {
    return "?"
  }
  let buf = StringBuilder()
  let mut count = 0
  for part in trimmed.split(" ") {
    let word = part.trim().to_owned()
    if !word.is_empty() && count < 2 {
      let chars = word.to_array()
      if !chars.is_empty() {
        let c = chars[0]
        let upper = if c >= 'a' && c <= 'z' {
          Int32::unsafe_to_char(c.to_int() - 32)
        } else {
          c
        }
        buf.write_char(upper)
        count += 1
      }
    }
  }
  let res = buf.to_string()
  if res.is_empty() {
    "?"
  } else {
    res
  }
}

///|
/// Circular or rounded avatar supporting RGBA image data or automatic text initials fallback,
/// plus an optional online/presence status dot rendered unclipped on the outer wrapper.
pub fn avatar(
  name : String,
  image_rgba? : Bytes,
  img_width~ : Int32 = 0,
  img_height~ : Int32 = 0,
  size~ : Float = 36.0,
  round~ : Bool = true,
  status? : AvatarStatus,
  bg_color? : @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  let corner = if round { size / 2.0 } else { 8.0 }
  let inner : @ui_dsl.Node = match image_rgba {
    Some(rgba) if img_width > 0 && img_height > 0 =>
      @ui_dsl.image_rgba(
        rgba,
        img_width~,
        img_height~,
        width=@ui_protocol.Size::Px(size),
        height=@ui_protocol.Size::Px(size),
        radius=corner,
      )
    _ => {
      let initials = extract_initials(name)
      let font_sz = size * 0.4
      @ui_dsl.text(
        initials,
        size=if font_sz < 11.0 { 11.0 } else { font_sz },
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_on_accent,
      )
    }
  }
  let face = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(size),
      @ui_dsl.h(size),
      @ui_dsl.radius(corner),
      @ui_dsl.clip_overflow(enabled=true),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() {
        match bg_color {
          Some(c) => c
          None => @ui_dsl.use_theme().accent_primary
        }
      }),
    ]),
    children=[inner],
  )
  let children : Array[@ui_dsl.Node] = [face]
  if status is Some(st) {
    let scaled_dot : Float = size * (0.26 : Float)
    let dot_size : Float = if scaled_dot > (10.0 : Float) {
      scaled_dot
    } else if size >= (32.0 : Float) {
      (10.0 : Float)
    } else if scaled_dot > (8.0 : Float) {
      scaled_dot
    } else {
      (8.0 : Float)
    }
    let dot = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      right=-1.0,
      bottom=-1.0,
      z_index=5,
      style=@ui_dsl.Style::of([
        @ui_dsl.w(dot_size),
        @ui_dsl.h(dot_size),
        @ui_dsl.radius(999.0),
        @ui_dsl.animate(motion_color_transition()),
        @ui_dsl.border_dyn(fn() {
          ((2.0 : Float), @ui_dsl.use_theme().bg_surface)
        }),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          match st {
            Online => t.success
            Busy => t.danger
            Away => t.warning
            Offline => t.text_muted
          }
        }),
      ]),
    )
    children.push(dot)
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.w(size),
      @ui_dsl.h(size),
    ]),
    test_id?,
    children~,
  )
}

///|
/// Empty state placeholder card with sleek Naive UI-inspired empty emblem, title, description,
/// optional primary action, and `fade-down` enter animation.
pub fn empty_state(
  title : String,
  description~ : String = "",
  icon_text~ : String = "∅",
  action_label? : String,
  on_action? : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let use_default_emblem = icon_text == "∅" ||
    icon_text == "[ ]" ||
    icon_text == "[]" ||
    icon_text.is_empty()
  let emblem_inner : @ui_dsl.Node = if use_default_emblem {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(24.0),
        @ui_dsl.h(18.0),
        @ui_dsl.radius(4.0),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=3.0, right=4.0, bottom=3.0, left=4.0),
        ),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_dyn(fn() {
          (
            (1.5 : Float),
            color_with_alpha(@ui_dsl.use_theme().text_muted, b'\xB0'),
          )
        }),
      ]),
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(2.0),
            @ui_dsl.radius(1.0),
            @ui_dsl.bg_dyn(fn() {
              color_with_alpha(@ui_dsl.use_theme().text_muted, b'\x99')
            }),
          ]),
        ),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(8.0),
            @ui_dsl.h(2.5),
            @ui_dsl.radius(1.5),
            @ui_dsl.bg_dyn(fn() {
              color_with_alpha(@ui_dsl.use_theme().text_muted, b'\x66')
            }),
          ]),
        ),
      ],
    )
  } else {
    let icon_node = @ui_dsl.text(
      icon_text,
      size=20.0,
      color=@ui_dsl.use_theme_peek().text_muted,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(icon_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 20.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    icon_node
  }
  let title_node = @ui_dsl.text(
    title,
    size=15.0,
    weight=@ui_protocol.FontWeight::SemiBold,
  )
  @ui_dsl.bind_text_style(title_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 15.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let children : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(52.0),
        @ui_dsl.h(52.0),
        @ui_dsl.radius(999.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.animate(motion_color_transition()),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      ]),
      children=[emblem_inner],
    ),
    title_node,
  ]
  if !description.is_empty() {
    let desc_node = @ui_dsl.text(
      description,
      size=13.0,
      color=@ui_dsl.use_theme_peek().text_secondary,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(desc_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 13.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    children.push(desc_node)
  }
  if action_label is Some(lbl) {
    children.push(
      button(lbl, variant=ButtonVariant::Primary, on_click=fn() {
        if on_action is Some(cb) {
          cb()
        }
      }),
    )
  }
  let node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(28.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
    ]),
    test_id?,
    children~,
  )
  @ui_dsl.animate_enter(
    node,
    from_opacity=0.0,
    from_ty=6.0,
    transition=motion_fade_down(),
  )
  node
}

///|
/// Metric / KPI card with fine-grained dynamic `value : () -> String` binding, trend badge,
/// and subtle fade-up entrance.
pub fn stat_card(
  title : String,
  value : () -> String,
  trend? : String,
  trend_positive~ : Bool = true,
  subtitle~ : String = "",
  test_id? : String,
) -> @ui_dsl.Node {
  let header_children : Array[@ui_dsl.Node] = [
    @ui_dsl.text(
      title,
      size=12.5,
      weight=@ui_protocol.FontWeight::Medium,
      color=@ui_dsl.use_theme_peek().text_secondary,
    ),
  ]
  if trend is Some(tr) {
    header_children.push(
      badge(
        tr,
        variant=if trend_positive {
          BadgeVariant::Success
        } else {
          BadgeVariant::Danger
        },
      ),
    )
  }
  let card_children : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      children=header_children,
    ),
    @ui_dsl.text_dyn(value, size=24.0, weight=@ui_protocol.FontWeight::Bold),
  ]
  if !subtitle.is_empty() {
    card_children.push(
      @ui_dsl.text(
        subtitle,
        size=12.0,
        color=@ui_dsl.use_theme_peek().text_muted,
      ),
    )
  }
  let node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad(16.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children=card_children,
  )
  @ui_dsl.animate_enter(
    node,
    from_opacity=0.0,
    from_ty=5.0,
    transition=motion_fade_down(),
  )
  node
}

///|
/// Key-value property item for `descriptions`.
#derive(Eq, Debug)
pub(all) struct DescriptionItem {
  label : String
  value : String
  span : UInt16
}

///|
/// Construct a `DescriptionItem`.
pub fn DescriptionItem::new(
  label~ : String,
  value~ : String,
  span~ : UInt16 = 1,
) -> DescriptionItem {
  { label, value, span, }
}

///|
/// Multi-column key-value property panel (desktop Inspector / details drawer).
pub fn descriptions(
  items : Array[DescriptionItem],
  title~ : String = "",
  columns~ : Int32 = 2,
  bordered~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
  let col_count = if columns < 1 { 1 } else { columns }
  let tracks : Array[@ui_protocol.GridTrack] = []
  for _ in 0..<col_count {
    tracks.push(@ui_protocol.GridTrack::Fr(1.0))
  }
  let cells : Array[@ui_dsl.Node] = []
  for item in items {
    let cell_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.pad_xy(12.0, 9.0),
      @ui_dsl.gap(3.0),
      @ui_dsl.radius(6.0),
      @ui_dsl.grid_column_span(if item.span == 0 { 1 } else { item.span }),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
    ]
    if bordered {
      cell_props.push(
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      )
    }
    cells.push(
      @ui_dsl.column(style=@ui_dsl.Style::of(cell_props), children=[
        @ui_dsl.text(
          item.label,
          size=11.5,
          weight=@ui_protocol.FontWeight::Medium,
          color=@ui_dsl.use_theme_peek().text_muted,
        ),
        @ui_dsl.text(item.value, size=13.5),
      ]),
    )
  }
  let grid_node = @ui_dsl.grid(
    columns=tracks,
    gap=8.0,
    row_gap=8.0,
    width=@ui_protocol.Size::Fill,
    children=cells,
  )
  let wrapper_children : Array[@ui_dsl.Node] = []
  if !title.is_empty() {
    wrapper_children.push(
      @ui_dsl.text(title, size=14.5, weight=@ui_protocol.FontWeight::SemiBold),
    )
  }
  wrapper_children.push(grid_node)
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(14.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children=wrapper_children,
  )
}

///|
/// Tone color for a `TimelineItem` node dot.
#derive(Eq, Debug)
pub(all) enum TimelineTone {
  Default
  Info
  Success
  Warning
  Danger
}

///|
/// Event entry for `timeline`.
#derive(Eq, Debug)
pub(all) struct TimelineItem {
  title : String
  description : String
  timestamp : String
  tone : TimelineTone
}

///|
/// Construct a `TimelineItem`.
pub fn TimelineItem::new(
  title~ : String,
  description~ : String = "",
  timestamp~ : String = "",
  tone~ : TimelineTone = TimelineTone::Default,
) -> TimelineItem {
  { title, description, timestamp, tone, }
}

///|
/// Vertical timeline with Naive UI hollow semantic rings, dead-center connecting rail,
/// timestamps, and staggered `fade-down` entry animations.
pub fn timeline(
  items : Array[TimelineItem],
  stagger_ms~ : Float = 35.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let rows : Array[@ui_dsl.Node] = []
  let total = items.length()
  for i in 0..<total {
    let item = items[i]
    let dot = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(10.0),
        @ui_dsl.h(10.0),
        @ui_dsl.radius(999.0),
        @ui_dsl.animate(motion_color_transition()),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_dyn(fn() {
          let t = @ui_dsl.use_theme()
          let c = match item.tone {
            Default => t.text_muted
            Info => t.accent_primary
            Success => t.success
            Warning => t.warning
            Danger => t.danger
          }
          ((2.0 : Float), c)
        }),
      ]),
    )
    let rail_children : Array[@ui_dsl.Node] = [dot]
    if i + 1 < total {
      rail_children.push(
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(2.0),
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.min_height(@ui_protocol.Size::Px(22.0)),
            @ui_dsl.radius(1.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
          ]),
        ),
      )
    }
    let body_children : Array[@ui_dsl.Node] = [
      @ui_dsl.text(
        item.title,
        size=13.5,
        weight=@ui_protocol.FontWeight::SemiBold,
      ),
    ]
    if !item.description.is_empty() {
      body_children.push(
        @ui_dsl.text(
          item.description,
          size=12.5,
          color=@ui_dsl.use_theme_peek().text_secondary,
        ),
      )
    }
    if !item.timestamp.is_empty() {
      body_children.push(
        @ui_dsl.text(
          item.timestamp,
          size=11.0,
          color=@ui_dsl.use_theme_peek().text_muted,
        ),
      )
    }
    let row = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.gap(12.0),
        @ui_dsl.align(@ui_protocol.Align::Stretch),
      ]),
      children=[
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(16.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=4.0)),
            @ui_dsl.gap(4.0),
          ]),
          children=rail_children,
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.gap(2.0),
            @ui_dsl.pad_edge(@ui_protocol.Edge::only(bottom=10.0)),
          ]),
          children=body_children,
        ),
      ],
    )
    @ui_dsl.animate_enter(
      row,
      from_opacity=0.0,
      from_ty=5.0,
      delay_ms=Float::from_int(i) * stagger_ms,
      transition=motion_fade_down(),
    )
    rows.push(row)
  }
  @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(2.0)]),
    test_id?,
    children=rows,
  )
}

///|
/// Keyboard shortcut keycap badge group (e.g. `kbd(["Ctrl", "K"])`).
pub fn kbd(
  keys : Array[String],
  separator~ : String = "+",
  test_id? : String,
) -> @ui_dsl.Node {
  let children : Array[@ui_dsl.Node] = []
  for i in 0..<keys.length() {
    if i > 0 && !separator.is_empty() {
      children.push(
        @ui_dsl.text(
          separator,
          size=11.0,
          color=@ui_dsl.use_theme_peek().text_muted,
        ),
      )
    }
    children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(6.0, 2.0),
          @ui_dsl.radius(5.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_strong)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=1.5,
              blur=0.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.2),
            ),
          ),
        ]),
        children=[
          @ui_dsl.text(
            keys[i],
            size=11.5,
            weight=@ui_protocol.FontWeight::Medium,
          ),
        ],
      ),
    )
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.gap(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id?,
    children~,
  )
}

///|
/// Tri-state checkbox status for `tree_view` nodes (`Unchecked`, `Indeterminate`, `Checked`).
#derive(Eq, Debug)
pub(all) enum TreeCheckState {
  Unchecked
  Indeterminate
  Checked
}

///|
/// Collect all item IDs from a flat pre-order `tree_view` item list (enables one-liner Expand All / Check All).
pub fn tree_collect_all_ids(
  items : Array[@ui_base.HeadlessTreeItem],
) -> Array[String] {
  let out : Array[String] = Array(capacity=items.length())
  for item in items {
    out.push(item.id)
  }
  out
}

///|
fn tree_array_has(arr : Array[String], id : String) -> Bool {
  for x in arr {
    if x == id {
      return true
    }
  }
  false
}

///|
fn tree_descendant_leaves_map(
  items : Array[@ui_base.HeadlessTreeItem],
) -> Map[String, Array[String]] {
  let n = items.length()
  let out : Map[String, Array[String]] = Map([])
  for i in 0..<n {
    let base_id = items[i].id
    if out.contains(base_id) {
      continue
    }
    let base_depth = items[i].depth
    let leaves : Array[String] = []
    let seen : Map[String, Bool] = Map([])
    let mut j = i + 1
    while j < n && items[j].depth > base_depth {
      let has_child_below = j + 1 < n && items[j + 1].depth > items[j].depth
      if !has_child_below {
        let cid = items[j].id
        if !seen.contains(cid) {
          seen[cid] = true
          leaves.push(cid)
        }
      }
      j += 1
    }
    out[base_id] = leaves
  }
  out
}

///|
/// Compute the recursive tri-state check status (`Unchecked` / `Indeterminate` / `Checked`)
/// of `node_id` within `items` given the currently `checked_ids`.
pub fn tree_node_check_state(
  items : Array[@ui_base.HeadlessTreeItem],
  checked_ids : Array[String],
  node_id : String,
) -> TreeCheckState {
  let leaves_map = tree_descendant_leaves_map(items)
  let leaves = match leaves_map.get(node_id) {
    Some(l) => l
    None => []
  }
  if leaves.is_empty() {
    if tree_array_has(checked_ids, node_id) {
      TreeCheckState::Checked
    } else {
      TreeCheckState::Unchecked
    }
  } else {
    let mut checked_count = 0
    for leaf_id in leaves {
      if tree_array_has(checked_ids, leaf_id) {
        checked_count += 1
      }
    }
    if checked_count == leaves.length() {
      TreeCheckState::Checked
    } else if checked_count > 0 {
      TreeCheckState::Indeterminate
    } else {
      TreeCheckState::Unchecked
    }
  }
}

///|
/// Ready-to-use desktop tree explorer built on `@ui_base.headless_tree` with depth indentation,
/// Naive UI hover & selection highlights, pointer cursor, reactive expand chevron (`▸` / `▾`),
/// tri-state checkable checkboxes with branch cascade (`Checked` / `Indeterminate` / `Unchecked`),
/// and optional reactive `filter_query` with automatic ancestor expansion and match tinting.
pub fn tree_view(
  items : Array[@ui_base.HeadlessTreeItem],
  selected? : @ui_reactive.Signal[String],
  expanded? : @ui_reactive.Signal[Array[String]],
  label~ : String = "Tree",
  indent_px~ : Float = 16.0,
  checkable~ : Bool = false,
  checked? : @ui_reactive.Signal[Array[String]],
  on_check~ : (Array[String]) -> Unit = fn(_) {  },
  filter_query? : @ui_reactive.Signal[String],
  on_select? : (String) -> Unit,
  on_toggle_expand? : (String, Bool) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let checked_sig = match checked {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let n = items.length()
  let leaves_by_id = tree_descendant_leaves_map(items)
  let descendants_by_id : Map[String, Array[String]] = Map([])
  for i in 0..<n {
    let base_id = items[i].id
    if descendants_by_id.contains(base_id) {
      continue
    }
    let base_depth = items[i].depth
    let all_desc : Array[String] = []
    let seen_desc : Map[String, Bool] = Map([])
    let mut j = i + 1
    while j < n && items[j].depth > base_depth {
      let did = items[j].id
      if !seen_desc.contains(did) {
        seen_desc[did] = true
        all_desc.push(did)
      }
      j += 1
    }
    descendants_by_id[base_id] = all_desc
  }
  let check_state_of = fn(arr : Array[String], id : String) -> TreeCheckState {
    let leaves = match leaves_by_id.get(id) {
      Some(l) => l
      None => []
    }
    if leaves.is_empty() {
      if tree_array_has(arr, id) {
        TreeCheckState::Checked
      } else {
        TreeCheckState::Unchecked
      }
    } else {
      let mut cnt = 0
      for leaf_id in leaves {
        if tree_array_has(arr, leaf_id) {
          cnt += 1
        }
      }
      if cnt == leaves.length() {
        TreeCheckState::Checked
      } else if cnt > 0 {
        TreeCheckState::Indeterminate
      } else {
        TreeCheckState::Unchecked
      }
    }
  }
  let toggle_checked = fn(id : String) {
    let cur = checked_sig.peek()
    let leaves = match leaves_by_id.get(id) {
      Some(l) => l
      None => []
    }
    if leaves.is_empty() {
      let next : Array[String] = []
      let mut found = false
      for x in cur {
        if x == id {
          found = true
        } else {
          next.push(x)
        }
      }
      if !found {
        next.push(id)
      }
      checked_sig.set(next)
      on_check(next)
    } else {
      let cur_state = check_state_of(cur, id)
      let all_desc = match descendants_by_id.get(id) {
        Some(d) => d
        None => []
      }
      let next : Array[String] = []
      if cur_state == TreeCheckState::Checked {
        // Cascade uncheck: remove all descendant leaves/sub-branches and self.
        for x in cur {
          if x != id && !tree_array_has(all_desc, x) {
            next.push(x)
          }
        }
      } else {
        // Cascade check: keep existing checked entries and add all missing descendant leaves.
        for x in cur {
          if x != id {
            next.push(x)
          }
        }
        for leaf_id in leaves {
          if !tree_array_has(next, leaf_id) {
            next.push(leaf_id)
          }
        }
      }
      checked_sig.set(next)
      on_check(next)
    }
  }

  let render_row = fn(
    item : @ui_base.HeadlessTreeItem,
    is_selected : () -> Bool,
    is_expanded : () -> Bool,
    is_matched : () -> Bool,
  ) -> @ui_dsl.Node {
    let hovered = @ui_reactive.use_signal(false)
    let left_pad : Float = 8.0 + Float::from_int(item.depth) * indent_px
    let chevron = if item.has_children {
      let glyph = @ui_dsl.text_dyn(
        fn() { if is_expanded() { "▾" } else { "▸" } },
        size=12.0,
        animate=motion_icon_switch(),
      )
      @ui_dsl.bind_text_style(glyph, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 12.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: if is_selected() {
            t.accent_primary
          } else if is_expanded() {
            t.text_secondary
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(16.0),
          @ui_dsl.h(16.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.animate(motion_icon_switch()),
        ]),
        children=[glyph],
      )
    } else {
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(16.0),
          @ui_dsl.h(16.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
        ]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(4.0),
              @ui_dsl.h(4.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.bg_dyn(fn() {
                color_with_alpha(@ui_dsl.use_theme().text_muted, b'\x66')
              }),
            ]),
          ),
        ],
      )
    }
    let lbl = @ui_dsl.text(item.label, size=13.0)
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      let matched = is_matched()
      let sel = is_selected()
      {
        font_size: 13.0,
        weight: if sel || matched {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if matched || sel {
          t.accent_primary
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let row_children : Array[@ui_dsl.Node] = [chevron]
    if checkable {
      let item_id = item.id
      let cur_chk = fn() { check_state_of(checked_sig.get(), item_id) }
      let check_mark = @ui_dsl.text_dyn(
        fn() {
          match cur_chk() {
            TreeCheckState::Checked => "✓"
            TreeCheckState::Indeterminate => "−"
            TreeCheckState::Unchecked => ""
          }
        },
        size=10.5,
        weight=@ui_protocol.FontWeight::Bold,
        color=@ui_dsl.use_theme_peek().text_on_accent,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(check_mark, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 10.5,
          weight: @ui_protocol.FontWeight::Bold,
          color: t.text_on_accent,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let chk_box = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(15.0),
          @ui_dsl.h(15.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            match cur_chk() {
              TreeCheckState::Checked | TreeCheckState::Indeterminate =>
                t.accent_primary
              TreeCheckState::Unchecked => t.bg_surface
            }
          }),
          @ui_dsl.border_dyn(fn() {
            let t = @ui_dsl.use_theme()
            match cur_chk() {
              TreeCheckState::Checked | TreeCheckState::Indeterminate =>
                ((1.0 : Float), t.accent_primary)
              TreeCheckState::Unchecked => ((1.0 : Float), t.border_strong)
            }
          }),
          @ui_dsl.animate(@ui_protocol.Transition::snappy()),
        ]),
        test_id="tree-check-\{item_id}",
        children=[check_mark],
      )
      let _ = @ui_base.headless_button(chk_box, "Toggle \{item.label}", on_press=fn() {
        toggle_checked(item_id)
      })
      row_children.push(chk_box)
    }
    row_children.push(lbl)
    let row_node = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(
            top=5.0,
            right=10.0,
            bottom=5.0,
            left=left_pad,
          ),
        ),
        @ui_dsl.gap(6.0),
        @ui_dsl.radius(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.animate(motion_color_transition()),
        @ui_dsl.animate_layout(),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if is_selected() {
            color_with_alpha(t.accent_primary, b'\x22')
          } else if is_matched() {
            color_with_alpha(t.accent_primary, b'\x12')
          } else if hovered.get() {
            t.bg_surface_secondary
          } else {
            transparent_color()
          }
        }),
      ]),
      test_id="tree-node-\{item.id}",
      children=row_children,
    )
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
    row_node
  }

  match filter_query {
    None =>
      @ui_base.headless_tree(
        items,
        selected?,
        expanded?,
        label~,
        on_select?,
        on_toggle_expand?,
        test_id?,
        render_item=fn(item, is_selected, is_expanded) {
          render_row(item, is_selected, is_expanded, fn() { false })
        },
      )
    Some(q_sig) => {
      let sel_sig = match selected {
        Some(s) => s
        None => @ui_reactive.use_signal(if n > 0 { items[0].id } else { "" })
      }
      let exp_sig = match expanded {
        Some(e) => e
        None => @ui_reactive.use_signal([])
      }
      let ancestors : Array[Array[String]] = Array(capacity=n)
      let anc_indices : Array[Array[Int32]] = Array(capacity=n)
      let stack : Array[(Int32, Int32, String)] = []
      for idx in 0..<n {
        let item = items[idx]
        while stack.length() > 0 && stack[stack.length() - 1].0 >= item.depth {
          let _ = stack.pop()
        }
        let anc : Array[String] = Array(capacity=stack.length())
        let a_idx : Array[Int32] = Array(capacity=stack.length())
        for entry in stack {
          a_idx.push(entry.1)
          anc.push(entry.2)
        }
        ancestors.push(anc)
        anc_indices.push(a_idx)
        stack.push((item.depth, idx, item.id))
      }
      let all_ancestors_expanded = fn(
        anc : Array[String],
        exp : Array[String],
      ) -> Bool {
        for anc_id in anc {
          if !tree_array_has(exp, anc_id) {
            return false
          }
        }
        true
      }
      let compute_filter = fn(
        q_raw : String,
      ) -> (Array[Bool], Array[Bool], Array[Bool]) {
        let q = q_raw.trim().to_lower()
        let direct : Array[Bool] = Array::make(n, false)
        let visible : Array[Bool] = Array::make(n, false)
        let forced_exp : Array[Bool] = Array::make(n, false)
        if q.length() == 0 {
          return (direct, visible, forced_exp)
        }
        for i in 0..<n {
          if items[i].label.to_lower().contains(q) {
            direct[i] = true
            visible[i] = true
            for anc_i in anc_indices[i] {
              visible[anc_i] = true
              forced_exp[anc_i] = true
            }
          }
        }
        (direct, visible, forced_exp)
      }
      let filter_memo = @ui_reactive.use_memo(fn() {
        compute_filter(q_sig.get())
      })
      let set_expanded = fn(id : String, expand : Bool) {
        let cur = exp_sig.peek()
        let already = tree_array_has(cur, id)
        if expand && !already {
          let next = cur.copy()
          next.push(id)
          exp_sig.set(next)
          if on_toggle_expand is Some(cb) {
            cb(id, true)
          }
        } else if !expand && already {
          let next : Array[String] = []
          for x in cur {
            if x != id {
              next.push(x)
            }
          }
          exp_sig.set(next)
          if on_toggle_expand is Some(cb) {
            cb(id, false)
          }
        }
      }
      let mount_item = fn(idx : Int32) -> @ui_dsl.Node {
        let item = items[idx]
        let tid = item.id
        let is_exp_fn = fn() -> Bool {
          let (_, _, forced_exp) = filter_memo.get()
          forced_exp[idx] || tree_array_has(exp_sig.get(), tid)
        }
        let is_match_fn = fn() -> Bool {
          let (direct, _, _) = filter_memo.get()
          direct[idx]
        }
        let node = render_row(
          item,
          fn() { sel_sig.get() == tid },
          is_exp_fn,
          is_match_fn,
        )
        let _ = @ui_reactive.use_effect(fn() {
          let is_sel = sel_sig.get() == tid
          let is_exp = is_exp_fn()
          let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
          if is_sel {
            bits = bits | @ui_protocol.A11Y_STATE_SELECTED
          }
          if item.has_children && is_exp {
            bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
          }
          @ui_protocol.emit_set_semantics(node.id(), {
            role: Some(@ui_protocol.A11yRole::ListItem),
            label: Some(item.label),
            value: Some(tid),
            description: None,
            state_bits: Some(bits),
          })
        })
        let handler = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => {
              sel_sig.set(tid)
              if on_select is Some(cb) {
                cb(tid)
              }
              if item.has_children {
                set_expanded(tid, !tree_array_has(exp_sig.peek(), tid))
              }
            }
            @ui_protocol.EventFrame::Key(
              kind=@ui_protocol.EventKind::KeyDown,
              key_code~,
              ..
            ) =>
              if key_code == @ui_protocol.KEY_RIGHT && item.has_children {
                set_expanded(tid, true)
              } else if key_code == @ui_protocol.KEY_LEFT && item.has_children {
                set_expanded(tid, false)
              } else {
                let raw_q = q_sig.peek()
                let q = raw_q.trim().to_lower()
                let cur_exp = exp_sig.peek()
                let (_, vis_flags, _) = filter_memo.peek()
                let visible_indices : Array[Int32] = []
                let mut vis_pos = 0
                for j in 0..<n {
                  let is_vis = if q.length() > 0 {
                    vis_flags[j]
                  } else {
                    all_ancestors_expanded(ancestors[j], cur_exp)
                  }
                  if is_vis {
                    if j == idx {
                      vis_pos = visible_indices.length()
                    }
                    visible_indices.push(j)
                  }
                }
                match
                  @ui_base.handle_roving_key(
                    key_code,
                    vis_pos,
                    visible_indices.length(),
                    orientation=@ui_base.NavOrientation::Vertical,
                    wrap=false,
                  ) {
                  @ui_base.RovingKeyAction::MoveTo(next_vis) =>
                    if next_vis >= 0 && next_vis < visible_indices.length() {
                      let next_id = items[visible_indices[next_vis]].id
                      sel_sig.set(next_id)
                      if on_select is Some(cb) {
                        cb(next_id)
                      }
                    }
                  @ui_base.RovingKeyAction::Activate(_) => {
                    sel_sig.set(tid)
                    if on_select is Some(cb) {
                      cb(tid)
                    }
                    if item.has_children {
                      set_expanded(tid, !tree_array_has(exp_sig.peek(), tid))
                    }
                  }
                  _ => ()
                }
              }
            _ => ()
          }
        })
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
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(handler)
        })
        node
      }
      let nodes : Array[@ui_dsl.Node] = Array(capacity=n)
      for idx in 0..<n {
        let anc = ancestors[idx]
        nodes.push(
          @ui_dsl.show(
            fn() {
              if q_sig.get().trim().length() > 0 {
                let (_, vis_flags, _) = filter_memo.get()
                vis_flags[idx]
              } else {
                all_ancestors_expanded(anc, exp_sig.get())
              }
            },
            fn() { mount_item(idx) },
          ),
        )
      }
      let container = @ui_dsl.column(test_id?, children=nodes)
      @ui_protocol.emit_set_semantics(container.id(), {
        role: Some(@ui_protocol.A11yRole::List),
        label: Some(label),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      container
    }
  }
}

///|
// ============================================================================
// Group 3: Status Feedback & Advanced Input
// (alert, spinner, result_view, file_dropzone, color_picker, pin_input)
// ============================================================================

///|
/// Semantic tone for `alert`.
#derive(Eq, Debug)
pub(all) enum AlertVariant {
  Info
  Success
  Warning
  Danger
}

///|
/// Inline alert banner (`Info` / `Success` / `Warning` / `Danger`) with optional dismiss button
/// and Naive UI `fade-in-height-expand` exit transition.
pub fn alert(
  title : String,
  description~ : String = "",
  variant~ : AlertVariant = AlertVariant::Info,
  closable~ : Bool = false,
  visible? : @ui_reactive.Signal[Bool],
  on_close? : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let is_visible = match visible {
    Some(sig) => sig
    None => @ui_reactive.use_signal(true)
  }
  let icon_glyph = match variant {
    Info => "ℹ"
    Success => "✓"
    Warning => "⚠"
    Danger => "✕"
  }
  let tone_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Info => t.accent_primary
      Success => t.success
      Warning => t.warning
      Danger => t.danger
    }
  }
  @ui_dsl.show(
    fn() { is_visible.get() },
    exit_transition=motion_height_expand(),
    fn() {
      let body : Array[@ui_dsl.Node] = [
        @ui_dsl.text(title, size=13.5, weight=@ui_protocol.FontWeight::SemiBold),
      ]
      if !description.is_empty() {
        body.push(
          @ui_dsl.text(
            description,
            size=12.5,
            color=@ui_dsl.use_theme_peek().text_secondary,
          ),
        )
      }
      let row_children : Array[@ui_dsl.Node] = [
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(22.0),
            @ui_dsl.h(22.0),
            @ui_dsl.radius(11.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.bg_dyn(fn() {
              color_with_alpha(tone_color(@ui_dsl.use_theme()), b'\x26')
            }),
          ]),
          children=[
            @ui_dsl.text(
              icon_glyph,
              size=12.0,
              weight=@ui_protocol.FontWeight::Bold,
              color=tone_color(@ui_dsl.use_theme_peek()),
            ),
          ],
        ),
        @ui_dsl.column(gap=2.0, flex_grow=1.0, children=body),
      ]
      if closable {
        row_children.push(
          button("×", variant=ButtonVariant::Ghost, test_id="alert-close", on_click=fn() {
            is_visible.set(false)
            if on_close is Some(cb) {
              cb()
            }
          }),
        )
      }
      let banner = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(14.0, 11.0),
          @ui_dsl.gap(10.0),
          @ui_dsl.radius(8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            color_with_alpha(tone_color(@ui_dsl.use_theme()), b'\x18')
          }),
          @ui_dsl.border_dyn(fn() {
            (
              (1.0 : Float),
              color_with_alpha(tone_color(@ui_dsl.use_theme()), b'\x66'),
            )
          }),
        ]),
        test_id?,
        children=row_children,
      )
      @ui_dsl.animate_enter(
        banner,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=motion_fade_down(),
      )
      @ui_dsl.with_semantics(
        banner,
        role=@ui_protocol.A11yRole::Alert,
        label=title,
      )
    },
  )
}

///|
/// Size preset for `spinner`.
#derive(Eq, Debug)
pub(all) enum SpinnerSize {
  Sm
  Md
  Lg
}

///|
/// Loading indicator (`Sm` / `Md` / `Lg`) with a smooth continuously rotating
/// `line-md:loading-twotone-loop` 270-degree arc over a subtle 20% track ring (zero Signal timers).
pub fn spinner(
  size~ : SpinnerSize = SpinnerSize::Md,
  label~ : String = "",
  test_id? : String,
) -> @ui_dsl.Node {
  let (arc_px, stroke_px, font_sz) : (Float, Double, Float) = match size {
    Sm => (16.0, 2.1, 12.0)
    Md => (22.0, 2.5, 13.0)
    Lg => (30.0, 3.0, 14.5)
  }
  let indicator = loading_arc_spinner(arc_px, stroke_px)
  let children : Array[@ui_dsl.Node] = [indicator]
  if !label.is_empty() {
    let lbl_node = @ui_dsl.text(
      label,
      size=font_sz,
      color=@ui_dsl.use_theme_peek().text_secondary,
    )
    @ui_dsl.bind_text_style(lbl_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: font_sz,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    children.push(lbl_node)
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.gap(8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id?,
    children~,
  )
}

///|
/// Semantic status for `result_view`.
#derive(Eq, Debug)
pub(all) enum ResultStatus {
  Success
  Error
  Warning
  Info
  Forbidden
  NotFound
}

///|
/// Full operation result panel (`Success` / `Error` / `Warning` / `Info` / `Forbidden` / `NotFound`)
/// with Naive UI `fade-in-scale-up` emblem and `fade-down` content transition.
pub fn result_view(
  status : ResultStatus,
  title : String,
  subtitle~ : String = "",
  actions~ : Array[@ui_dsl.Node] = [],
  test_id? : String,
) -> @ui_dsl.Node {
  let glyph = match status {
    Success => "✓"
    Error => "✕"
    Warning => "!"
    Info => "i"
    Forbidden => "403"
    NotFound => "404"
  }
  let tone = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match status {
      Success => t.success
      Error => t.danger
      Warning => t.warning
      Info => t.accent_primary
      Forbidden => t.danger
      NotFound => t.text_muted
    }
  }
  let emblem = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(58.0),
      @ui_dsl.h(58.0),
      @ui_dsl.radius(29.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(motion_spring_pop()),
      @ui_dsl.bg_dyn(fn() {
        color_with_alpha(tone(@ui_dsl.use_theme()), b'\x22')
      }),
      @ui_dsl.border_dyn(fn() { ((2.0 : Float), tone(@ui_dsl.use_theme())) }),
    ]),
    children=[
      @ui_dsl.text(
        glyph,
        size=if glyph.length() > 1 { 16.0 } else { 24.0 },
        weight=@ui_protocol.FontWeight::Bold,
        color=tone(@ui_dsl.use_theme_peek()),
      ),
    ],
  )
  @ui_dsl.animate_enter(
    emblem,
    from_opacity=0.0,
    from_ty=-8.0,
    transition=motion_spring_pop(),
  )
  let children : Array[@ui_dsl.Node] = [
    emblem,
    @ui_dsl.text(title, size=18.0, weight=@ui_protocol.FontWeight::Bold),
  ]
  if !subtitle.is_empty() {
    children.push(
      @ui_dsl.text(
        subtitle,
        size=13.5,
        color=@ui_dsl.use_theme_peek().text_secondary,
        align=@ui_protocol.TextAlign::Center,
      ),
    )
  }
  if !actions.is_empty() {
    children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.gap(8.0),
          @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=6.0)),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=actions,
      ),
    )
  }
  let panel = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(32.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.radius(12.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children~,
  )
  @ui_dsl.animate_enter(
    panel,
    from_opacity=0.0,
    from_ty=6.0,
    transition=motion_fade_down(),
  )
  panel
}

///|
fn ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    if c >= 'A' && c <= 'Z' {
      buf.write_char(Int32::unsafe_to_char(c.to_int() + 32))
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn file_matches_extensions(path : String, exts : Array[String]) -> Bool {
  if exts.is_empty() {
    return true
  }
  let lower_path = ascii_lower(path)
  for raw_ext in exts {
    let e = ascii_lower(raw_ext.trim().to_owned())
    let norm = if e.has_prefix(".") { e } else { ".\{e}" }
    if lower_path.has_suffix(norm) {
      return true
    }
  }
  false
}

///|
/// Desktop drag-and-drop file upload zone styled after Naive UI `NUploadDragger`, wired
/// directly to `@ui_dsl.on_file_drop` with extension validation, animated file list,
/// and compact circular removal controls.
pub fn file_dropzone(
  files : @ui_reactive.Signal[Array[String]],
  accept_extensions~ : Array[String] = [],
  title~ : String = "Drop files here",
  hint~ : String = "Drag and drop files from your desktop",
  multiple~ : Bool = true,
  on_files? : (Array[String]) -> Unit,
  on_rejected? : (Array[String]) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let rejected_msg = @ui_reactive.use_signal("")
  let is_active = @ui_reactive.use_signal(false)
  let arrow_glyph = @ui_dsl.text(
    "↑",
    size=15.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=@ui_dsl.use_theme_peek().accent_primary,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(arrow_glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 15.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.accent_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let upload_badge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(32.0),
      @ui_dsl.h(32.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
    ]),
    children=[arrow_glyph],
  )
  let title_node = @ui_dsl.text(
    title,
    size=14.0,
    weight=@ui_protocol.FontWeight::SemiBold,
  )
  @ui_dsl.bind_text_style(title_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let hint_node = @ui_dsl.text(
    hint,
    size=12.0,
    color=@ui_dsl.use_theme_peek().text_secondary,
  )
  @ui_dsl.bind_text_style(hint_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_secondary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let zone = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(18.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active.get() {
          color_with_alpha(t.accent_primary, b'\x10')
        } else {
          t.bg_surface_secondary
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if !rejected_msg.get().is_empty() {
          ((1.5 : Float), t.danger)
        } else if is_active.get() {
          ((1.5 : Float), t.border_focus)
        } else {
          ((1.5 : Float), t.border)
        }
      }),
    ]),
    test_id?,
    children=[
      upload_badge,
      title_node,
      hint_node,
      @ui_dsl.show(fn() { !rejected_msg.get().is_empty() }, fn() {
        @ui_dsl.text_dyn(
          fn() { rejected_msg.get() },
          size=12.0,
          color=@ui_dsl.use_theme_peek().danger,
        )
      }),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.align(@ui_protocol.Align::Stretch),
        ]),
        children=[
          @ui_dsl.for_each(
            fn() { files.get() },
            key=fn(p) { p },
            fn(path) {
              let p = path
              let file_lbl = @ui_dsl.text(p, size=12.5)
              @ui_dsl.bind_text_style(file_lbl, fn() {
                let t = @ui_dsl.use_theme()
                {
                  font_size: 12.5,
                  weight: @ui_protocol.FontWeight::Regular,
                  color: t.text_primary,
                  align: @ui_protocol.TextAlign::Left,
                  monospace: false,
                }
              })
              let dismiss_glyph = @ui_dsl.text(
                "×",
                size=12.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=@ui_dsl.use_theme_peek().text_muted,
                align=@ui_protocol.TextAlign::Center,
              )
              @ui_dsl.bind_text_style(dismiss_glyph, fn() {
                let t = @ui_dsl.use_theme()
                {
                  font_size: 12.0,
                  weight: @ui_protocol.FontWeight::Medium,
                  color: t.text_muted,
                  align: @ui_protocol.TextAlign::Center,
                  monospace: false,
                }
              })
              let dismiss_btn = @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(20.0),
                  @ui_dsl.h(20.0),
                  @ui_dsl.radius(999.0),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.justify(@ui_protocol.Justify::Center),
                  @ui_dsl.animate(motion_color_transition()),
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                  @ui_dsl.border_dyn(fn() {
                    ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                  }),
                ]),
                children=[dismiss_glyph],
              )
              let _ = @ui_base.headless_button(dismiss_btn, "Remove \{p}", on_press=fn() {
                files.update(fn(arr) {
                  let kept : Array[String] = []
                  for item in arr {
                    if item != p {
                      kept.push(item)
                    }
                  }
                  kept
                })
              })
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.pad_xy(10.0, 6.0),
                  @ui_dsl.gap(8.0),
                  @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                  @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.animate(motion_color_transition()),
                  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                  @ui_dsl.border_dyn(fn() {
                    ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                  }),
                ]),
                children=[file_lbl, dismiss_btn],
              )
            },
            gap=4.0,
            stagger_ms=30.0,
            enter_ty=4.0,
            enter_transition=motion_fade_down(),
          ),
        ],
      ),
    ],
  )
  let focus_hid = @ui_protocol.register_handler(fn(evt) {
    if evt is @ui_protocol.EventFrame::Focus(focused~) {
      is_active.set(focused)
    }
  })
  @ui_protocol.emit_bind_event(
    zone.id(),
    @ui_protocol.EventKind::FocusChange,
    focus_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(focus_hid) })
  @ui_dsl.on_file_drop(zone, fn(paths, _x, _y) {
    let accepted : Array[String] = []
    let rejected : Array[String] = []
    for p in paths {
      if file_matches_extensions(p, accept_extensions) {
        accepted.push(p)
      } else {
        rejected.push(p)
      }
    }
    if !rejected.is_empty() {
      rejected_msg.set("Unsupported file type (\{rejected.length()})")
      if on_rejected is Some(cb) {
        cb(rejected)
      }
    } else {
      rejected_msg.set("")
    }
    if !accepted.is_empty() {
      let next_files = if multiple {
        let merged = files.peek().copy()
        for p in accepted {
          if !merged.contains(p) {
            merged.push(p)
          }
        }
        merged
      } else {
        [accepted[0]]
      }
      files.set(next_files)
      if on_files is Some(cb) {
        cb(next_files)
      }
    }
  })
  zone
}

///|
fn hex_digit_char(n : Int32) -> Char {
  let v = n & 0xF
  if v < 10 {
    Int32::unsafe_to_char('0'.to_int() + v)
  } else {
    Int32::unsafe_to_char('A'.to_int() + (v - 10))
  }
}

///|
fn format_hex_color(c : @ui_protocol.Color) -> String {
  let buf = StringBuilder()
  buf.write_char('#')
  let r = c.r.to_int()
  let g = c.g.to_int()
  let b = c.b.to_int()
  buf.write_char(hex_digit_char(r >> 4))
  buf.write_char(hex_digit_char(r))
  buf.write_char(hex_digit_char(g >> 4))
  buf.write_char(hex_digit_char(g))
  buf.write_char(hex_digit_char(b >> 4))
  buf.write_char(hex_digit_char(b))
  buf.to_string()
}

///|
fn parse_hex_nibble(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 'a'.to_int() + 10)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
/// Parse `#RRGGBB` or `RRGGBB` into a `@ui_protocol.Color`.
pub fn parse_hex_color(raw : String) -> @ui_protocol.Color? {
  let trimmed = raw.trim().to_owned()
  let chars = trimmed.to_array()
  let start = if chars.length() > 0 && chars[0] == '#' { 1 } else { 0 }
  if chars.length() - start != 6 {
    return None
  }
  let nibs : Array[Int32] = []
  for i in start..<(start + 6) {
    match parse_hex_nibble(chars[i]) {
      Some(n) => nibs.push(n)
      None => return None
    }
  }
  let r = nibs[0] * 16 + nibs[1]
  let g = nibs[2] * 16 + nibs[3]
  let b = nibs[4] * 16 + nibs[5]
  Some(@ui_protocol.Color::rgb(r, g, b))
}

///|
fn default_color_presets() -> Array[@ui_protocol.Color] {
  [
    @ui_protocol.Color::hex(0x18A058U),
    @ui_protocol.Color::hex(0x2080F0U),
    @ui_protocol.Color::hex(0x7C3AEDU),
    @ui_protocol.Color::hex(0xF0A020U),
    @ui_protocol.Color::hex(0xD03050U),
    @ui_protocol.Color::hex(0x0EA5E9U),
    @ui_protocol.Color::hex(0xEC4899U),
    @ui_protocol.Color::hex(0x334155U),
  ]
}

///|
/// Compact desktop color picker with preset swatches, two-way Hex `#RRGGBB` input, and
/// Naive UI `fade-in-scale-up` popover + spring active swatch animations.
pub fn color_picker(
  value : @ui_reactive.Signal[@ui_protocol.Color],
  presets? : Array[@ui_protocol.Color],
  show_hex_input~ : Bool = true,
  on_change? : (@ui_protocol.Color) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let palette = match presets {
    Some(p) if !p.is_empty() => p
    _ => default_color_presets()
  }
  let open = @ui_reactive.use_signal(false)
  let hex_text = @ui_reactive.use_signal(format_hex_color(value.peek()))
  let _ = @ui_reactive.use_watch(fn() { value.get() }, fn(next, _prev) {
    let formatted = format_hex_color(next)
    if hex_text.peek() != formatted {
      hex_text.set(formatted)
    }
  })
  let _ = @ui_reactive.use_watch(fn() { hex_text.get() }, fn(raw, _prev) {
    if parse_hex_color(raw) is Some(parsed) {
      if value.peek() != parsed {
        value.set(parsed)
        if on_change is Some(cb) {
          cb(parsed)
        }
      }
    }
  })
  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(8.0, 5.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.radius(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id="color-picker-trigger",
    children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() { value.get() }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_strong)
          }),
        ]),
      ),
      @ui_dsl.text_dyn(fn() { format_hex_color(value.get()) }, size=12.5),
    ],
  )
  let _ = @ui_base.headless_button(trigger, "Choose color", on_press=fn() {
    open.update(fn(v) { !v })
  })
  let trig_rect = @ui_dsl.use_node_rect(trigger)
  let panel_w : Float = 216.0
  let est_h : Float = if show_hex_input { 148.0 } else { 96.0 }
  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=695,
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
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
    @ui_protocol.emit_bind_event(bd.id(), @ui_protocol.EventKind::Click, bd_hid)
    @ui_protocol.emit_bind_event(
      bd.id(),
      @ui_protocol.EventKind::KeyDown,
      bd_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
    bd
  })
  let popover = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_ty=-4.0,
    exit_sx=0.94,
    exit_sy=0.94,
    fn() {
      let swatches : Array[@ui_dsl.Node] = []
      for idx in 0..<palette.length() {
        let swatch_color = palette[idx]
        let sw = @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(24.0),
            @ui_dsl.h(24.0),
            @ui_dsl.radius(5.0),
            @ui_dsl.bg(swatch_color),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.animate(motion_spring_pop()),
            @ui_dsl.border_dyn(fn() {
              if value.get() == swatch_color {
                ((2.0 : Float), @ui_dsl.use_theme().text_primary)
              } else {
                ((1.0 : Float), @ui_dsl.use_theme().border)
              }
            }),
            @ui_dsl.transform_dyn(fn() {
              if value.get() == swatch_color {
                @ui_protocol.Transform2D::scale(1.12, 1.12)
              } else {
                @ui_protocol.Transform2D::identity()
              }
            }),
          ]),
          test_id="color-swatch-\{idx}",
        )
        let _ = @ui_base.headless_button(sw, format_hex_color(swatch_color), on_press=fn() {
          value.set(swatch_color)
          hex_text.set(format_hex_color(swatch_color))
          if on_change is Some(cb) {
            cb(swatch_color)
          }
        })
        swatches.push(sw)
      }
      let panel_children : Array[@ui_dsl.Node] = [
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.gap(6.0),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
          ]),
          children=swatches,
        ),
      ]
      if show_hex_input {
        panel_children.push(
          text_input(
            hex_text,
            placeholder="#RRGGBB",
            width=@ui_protocol.Size::Fill,
            test_id="color-picker-hex",
          ),
        )
      }
      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=696,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(panel_w),
          @ui_dsl.pad(10.0),
          @ui_dsl.gap(8.0),
          @ui_dsl.radius(8.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=6.0,
              blur=16.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.22),
            ),
          ),
        ]),
        test_id="color-picker-panel",
        children=panel_children,
      )
      @ui_protocol.emit_set_semantics(panel.id(), {
        role: Some(@ui_protocol.A11yRole::Group),
        label: Some("Color picker"),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
      })
      let panel_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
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
        let mut left_px = r.x
        let max_left = vp_w - panel_w - (8.0 : Float)
        if left_px > max_left {
          left_px = max_left
        }
        if left_px < (8.0 : Float) {
          left_px = (8.0 : Float)
        }
        let below_top = r.y + r.height + (6.0 : Float)
        let top_px = if below_top + est_h > vp_h - (8.0 : Float) &&
          r.y - est_h - (6.0 : Float) >= (8.0 : Float) {
          r.y - est_h - (6.0 : Float)
        } else {
          below_top
        }
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(left_px),
          top: Some(top_px),
        }
      })
      @ui_dsl.animate_enter(
        panel,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=motion_fade_in_scale_up(),
      )
      panel
    },
  )
  @ui_dsl.column(gap=0.0, test_id?, children=[trigger, backdrop_layer, popover])
}

///|
fn is_pin_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn string_to_pin_slots(raw : String, n : Int32) -> Array[String] {
  let slots : Array[String] = Array::make(n, "")
  let mut pos = 0
  for c in raw {
    if pos >= n {
      break
    }
    if is_pin_char(c) {
      let sb = StringBuilder()
      sb.write_char(c)
      slots[pos] = sb.to_string()
      pos += 1
    }
  }
  slots
}

///|
fn pin_slots_to_string(slots : Array[String]) -> String {
  let sb = StringBuilder()
  for s in slots {
    if !s.is_empty() {
      sb.write_string(s)
    }
  }
  sb.to_string()
}

///|
fn pin_slots_filled_count(slots : Array[String]) -> Int32 {
  let mut cnt = 0
  for s in slots {
    if !s.is_empty() {
      cnt += 1
    }
  }
  cnt
}

///|
fn pin_focus_glow(
  c : @ui_protocol.Color,
  active : Bool,
) -> @ui_protocol.BoxShadow {
  if active {
    @ui_protocol.BoxShadow::new(
      offset_x=0.0,
      offset_y=0.0,
      blur=4.0,
      spread=2.0,
      color=@ui_protocol.Color::rgba(
        c.r.to_int(),
        c.g.to_int(),
        c.b.to_int(),
        0.25,
      ),
    )
  } else {
    @ui_protocol.BoxShadow::new(
      offset_x=0.0,
      offset_y=0.0,
      blur=0.0,
      spread=0.0,
      color=@ui_protocol.Color::rgba(
        c.r.to_int(),
        c.g.to_int(),
        c.b.to_int(),
        0.0,
      ),
    )
  }
}

///|
/// Segmented OTP / verification PIN input (`N` cells bound to `Signal[String]`) with
/// Naive UI active-cell focus glow, hover border highlight, spring pop micro-animation,
/// slot-indexed typing/overwriting, `Backspace`/`Delete`/Arrow/`Home`/`End`, and multi-char paste.
pub fn pin_input(
  value : @ui_reactive.Signal[String],
  length~ : Int32 = 6,
  mask~ : Bool = false,
  disabled~ : Bool = false,
  on_change? : (String) -> Unit,
  on_complete? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let n = if length < 1 { 1 } else { length }
  let slots = @ui_reactive.use_signal(string_to_pin_slots(value.peek(), n))
  let init_filled = pin_slots_filled_count(slots.peek())
  let active_slot = @ui_reactive.use_signal(
    if init_filled >= n {
      n - 1
    } else {
      init_filled
    },
  )
  let focused = @ui_reactive.use_signal(false)
  let focused_flags : Array[Bool] = Array::make(n + 1, false)
  let syncing_internal : Ref[Bool] = Ref(false)
  let cell_ids : Array[@ui_protocol.NodeId] = []
  let cleanup_hids : Array[@ui_protocol.HandlerId] = []

  let _ = @ui_reactive.use_watch(fn() { value.get() }, fn(next_val, _prev) {
    if !syncing_internal.val {
      let next_slots = string_to_pin_slots(next_val, n)
      slots.set(next_slots)
      let cnt = pin_slots_filled_count(next_slots)
      active_slot.set(if cnt >= n { n - 1 } else { cnt })
    }
  })

  let focus_slot = fn(idx : Int32) {
    let clamped = if idx < 0 { 0 } else if idx >= n { n - 1 } else { idx }
    active_slot.set(clamped)
    if clamped < cell_ids.length() {
      @ui_protocol.request_focus(cell_ids[clamped])
    }
  }

  let commit_slots = fn(next_slots : Array[String], fire_complete : Bool) {
    slots.set(next_slots)
    let joined = pin_slots_to_string(next_slots)
    syncing_internal.val = true
    value.set(joined)
    syncing_internal.val = false
    if on_change is Some(cb) {
      cb(joined)
    }
    if fire_complete && pin_slots_filled_count(next_slots) == n {
      if on_complete is Some(cb) {
        cb(joined)
      }
    }
  }

  let apply_text_at_active = fn(raw : String) {
    if disabled {
      return
    }
    let valid_chars : Array[Char] = []
    for c in raw {
      if is_pin_char(c) {
        valid_chars.push(c)
      }
    }
    if valid_chars.is_empty() {
      return
    }
    let next_slots = slots.peek().copy()
    let mut pos = active_slot.peek()
    for c in valid_chars {
      if pos >= n {
        break
      }
      let sb = StringBuilder()
      sb.write_char(c)
      next_slots[pos] = sb.to_string()
      pos += 1
    }
    let next_active = if pos >= n { n - 1 } else { pos }
    focus_slot(next_active)
    commit_slots(next_slots, true)
  }

  let handle_key_event = fn(key_code : UInt32, modifiers : Byte) {
    if disabled {
      return
    }
    let has_ctrl_or_meta = (
        modifiers & (@ui_protocol.KEY_MOD_CTRL | @ui_protocol.KEY_MOD_META)
      ) !=
      b'\x00'
    if has_ctrl_or_meta && key_code == @ui_protocol.KEY_V {
      apply_text_at_active(@ui_protocol.clipboard_get_text())
      return
    }
    let pos = active_slot.peek()
    if key_code == @ui_protocol.KEY_BACKSPACE {
      let next_slots = slots.peek().copy()
      if !next_slots[pos].is_empty() {
        next_slots[pos] = ""
        commit_slots(next_slots, false)
      } else if pos > 0 {
        next_slots[pos - 1] = ""
        focus_slot(pos - 1)
        commit_slots(next_slots, false)
      }
    } else if key_code == @ui_protocol.KEY_DELETE {
      let next_slots = slots.peek().copy()
      if !next_slots[pos].is_empty() {
        next_slots[pos] = ""
        commit_slots(next_slots, false)
      }
    } else if key_code == @ui_protocol.KEY_LEFT {
      if pos > 0 {
        focus_slot(pos - 1)
      }
    } else if key_code == @ui_protocol.KEY_RIGHT {
      if pos + 1 < n {
        focus_slot(pos + 1)
      }
    } else if key_code == @ui_protocol.KEY_HOME {
      focus_slot(0)
    } else if key_code == @ui_protocol.KEY_END {
      focus_slot(n - 1)
    }
  }

  let update_focus_flag = fn(flag_idx : Int32, is_focused : Bool) {
    focused_flags[flag_idx] = is_focused
    if is_focused && flag_idx < n {
      active_slot.set(flag_idx)
    }
    let mut any_f = false
    for f in focused_flags {
      if f {
        any_f = true
        break
      }
    }
    focused.set(any_f)
  }

  let text_hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Text(content~, ..) =>
        apply_text_at_active(content)
      _ => ()
    }
  })
  cleanup_hids.push(text_hid)

  let key_hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        ..
      ) => handle_key_event(key_code, modifiers)
      _ => ()
    }
  })
  cleanup_hids.push(key_hid)

  let cells : Array[@ui_dsl.Node] = []
  for i in 0..<n {
    let idx = i
    let hovered = @ui_reactive.use_signal(false)
    let cell_tid = match test_id {
      Some(prefix) => "\{prefix}-cell-\{idx}"
      None => "pin-cell-\{idx}"
    }
    let cell = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(38.0),
        @ui_dsl.h(42.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.cursor(
          if disabled {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Text
          },
        ),
        @ui_dsl.animate(motion_spring_pop()),
        @ui_dsl.visual_dyn(fn() {
          let t = @ui_dsl.use_theme()
          let is_active = !disabled && focused.get() && active_slot.get() == idx
          let is_hov = !disabled && hovered.get()
          let bc = if is_active {
            t.border_focus
          } else if is_hov {
            t.accent_hover
          } else {
            t.border
          }
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(t.bg_surface),
            radius: Some((8.0 : Float)),
            border_width: Some(
              if is_active {
                (1.5 : Float)
              } else {
                (1.0 : Float)
              },
            ),
            border_color: Some(bc),
            shadow: Some(pin_focus_glow(t.border_focus, is_active)),
            opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
          }
        }),
        @ui_dsl.transform_dyn(fn() {
          if !disabled && focused.get() && active_slot.get() == idx {
            @ui_protocol.Transform2D::scale(1.04, 1.04)
          } else {
            @ui_protocol.Transform2D::identity()
          }
        }),
      ]),
      test_id=cell_tid,
      children=[
        @ui_dsl.text_dyn(
          fn() {
            let cur = slots.get()
            let ch = if idx < cur.length() { cur[idx] } else { "" }
            if ch.is_empty() {
              ""
            } else if mask {
              "•"
            } else {
              ch
            }
          },
          size=16.0,
          weight=@ui_protocol.FontWeight::SemiBold,
        ),
      ],
    )
    cell_ids.push(cell.id())
    let mut cell_bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      cell_bits = cell_bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    @ui_protocol.emit_set_semantics(cell.id(), {
      role: Some(@ui_protocol.A11yRole::TextInput),
      label: Some("PIN digit \{idx + 1}"),
      value: None,
      description: None,
      state_bits: Some(cell_bits),
    })
    let click_hid = @ui_protocol.register_handler(fn(_) {
      if !disabled {
        active_slot.set(idx)
        update_focus_flag(idx, true)
        @ui_protocol.request_focus(cell.id())
      }
    })
    let focus_hid = @ui_protocol.register_handler(fn(evt) {
      if evt is @ui_protocol.EventFrame::Focus(focused=is_f) {
        update_focus_flag(idx, is_f)
      }
    })
    let enter_hid = @ui_protocol.register_handler(fn(_) { hovered.set(true) })
    let leave_hid = @ui_protocol.register_handler(fn(_) { hovered.set(false) })
    cleanup_hids.push(click_hid)
    cleanup_hids.push(focus_hid)
    cleanup_hids.push(enter_hid)
    cleanup_hids.push(leave_hid)
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::Click,
      click_hid,
    )
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::FocusChange,
      focus_hid,
    )
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::PointerEnter,
      enter_hid,
    )
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::PointerLeave,
      leave_hid,
    )
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::TextInput,
      text_hid,
    )
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::ImeCommit,
      text_hid,
    )
    @ui_protocol.emit_bind_event(
      cell.id(),
      @ui_protocol.EventKind::KeyDown,
      key_hid,
    )
    cells.push(cell)
  }
  let container = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.gap(8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id?,
    children=cells,
  )
  let container_focus_hid = @ui_protocol.register_handler(fn(evt) {
    if evt is @ui_protocol.EventFrame::Focus(focused=is_f) {
      update_focus_flag(n, is_f)
    }
  })
  cleanup_hids.push(container_focus_hid)
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::TextInput,
    text_hid,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::ImeCommit,
    text_hid,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::KeyDown,
    key_hid,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::FocusChange,
    container_focus_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    for hid in cleanup_hids {
      @ui_protocol.unregister_handler(hid)
    }
  })
  @ui_dsl.with_semantics(
    container,
    role=@ui_protocol.A11yRole::TextInput,
    label="PIN Input",
    state_bits=if disabled {
      @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_DISABLED
    } else {
      @ui_protocol.A11Y_STATE_FOCUSABLE
    },
  )
}

///|
/// Naive UI-aligned alias for `pin_input`.
pub fn input_otp(
  value : @ui_reactive.Signal[String],
  length~ : Int32 = 6,
  mask~ : Bool = false,
  disabled~ : Bool = false,
  on_change? : (String) -> Unit,
  on_complete? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  pin_input(
    value,
    length~,
    mask~,
    disabled~,
    on_change?,
    on_complete?,
    test_id?,
  )
}

///|
/// Chevron arrow placement for `collapse` panel headers.
#derive(Eq, Debug)
pub(all) enum CollapseArrowPlacement {
  Left
  Right
}

///|
/// Panel descriptor for `collapse`.
pub(all) struct CollapseItem {
  id : String
  title : String
  content : () -> @ui_dsl.Node
  extra : (() -> @ui_dsl.Node)?
  disabled : Bool
}

///|
/// Construct a `CollapseItem` with optional right-side `extra` slot and `disabled` flag.
pub fn CollapseItem::new(
  id~ : String,
  title~ : String,
  extra? : () -> @ui_dsl.Node,
  disabled~ : Bool = false,
  content : () -> @ui_dsl.Node,
) -> CollapseItem {
  { id, title, content, extra, disabled, }
}

///|
/// Naive UI-inspired multi-panel collapsible group (`collapse`) supporting multi-open or
/// exclusive `accordion=true` mode, left/right `arrow_placement`, minimalist hairline default
/// (`bordered=false`) or card container (`bordered=true`), smooth GPU-rotated chevron,
/// optional `header-extra` slots, disabled items, reactive `A11Y_STATE_EXPANDED`, and 120Hz transitions.
pub fn collapse(
  items : Array[CollapseItem],
  expanded? : @ui_reactive.Signal[Array[String]],
  accordion~ : Bool = false,
  arrow_placement~ : CollapseArrowPlacement = CollapseArrowPlacement::Left,
  bordered~ : Bool = false,
  on_change? : (Array[String]) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let exp_sig = match expanded {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let toggle_panel = fn(id : String) {
    let cur = exp_sig.peek()
    let is_open = tree_array_has(cur, id)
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
  let panels : Array[@ui_dsl.Node] = []
  let chev_tr = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  for i in 0..<items.length() {
    let item = items[i]
    let pid = item.id
    let is_disabled = item.disabled
    let is_open = fn() { tree_array_has(exp_sig.get(), pid) }
    let hovered = @ui_reactive.use_signal(false)
    let t0 = @ui_dsl.use_theme_peek()
    if i > 0 {
      panels.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(1.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
            @ui_dsl.animate(motion_color_transition()),
          ]),
        ),
      )
    }
    let chev_glyph = @ui_dsl.text(
      "▸",
      size=12.5,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_muted,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(chev_glyph, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.5,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: if is_disabled {
          t.text_muted
        } else if is_open() || hovered.get() {
          t.text_primary
        } else {
          t.text_secondary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let chev_box = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(16.0),
        @ui_dsl.h(16.0),
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.animate(chev_tr),
        @ui_dsl.transform_dyn(fn() {
          if is_open() {
            {
              tx: 0.0,
              ty: 0.0,
              sx: 1.0,
              sy: 1.0,
              rotation: (1.5707963 : Float),
            }
          } else {
            @ui_protocol.Transform2D::identity()
          }
        }),
      ]),
      children=[chev_glyph],
    )
    let title_txt = @ui_dsl.text(
      item.title,
      size=14.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_primary,
    )
    @ui_dsl.bind_text_style(title_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 14.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: if is_disabled {
          t.text_muted
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let title_wrap = @ui_dsl.column(
      flex_grow=1.0,
      min_width=@ui_protocol.Size::Px(0.0),
      children=[title_txt],
    )
    let left_group : Array[@ui_dsl.Node] = match arrow_placement {
      Left => [chev_box, title_wrap]
      Right => [title_wrap]
    }
    let right_group : Array[@ui_dsl.Node] = []
    if item.extra is Some(render_extra) {
      right_group.push(
        @ui_dsl.row(align=@ui_protocol.Align::Center, flex_shrink=0.0, children=[
          render_extra(),
        ]),
      )
    }
    if arrow_placement == CollapseArrowPlacement::Right {
      right_group.push(chev_box)
    }
    let header_children : Array[@ui_dsl.Node] = [
      @ui_dsl.row(
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        gap=8.0,
        align=@ui_protocol.Align::Center,
        children=left_group,
      ),
    ]
    if !right_group.is_empty() {
      header_children.push(
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_shrink=0.0,
          children=right_group,
        ),
      )
    }
    let hdr_tid = match test_id {
      Some(prefix) => Some("\{prefix}-header-\{pid}")
      None => Some("collapse-header-\{pid}")
    }
    let header_pad = if bordered {
      @ui_protocol.Edge::symmetric(vertical=12.0, horizontal=14.0)
    } else {
      @ui_protocol.Edge::symmetric(vertical=12.0, horizontal=4.0)
    }
    let header = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_edge(header_pad),
        @ui_dsl.gap(10.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.radius(if bordered { (0.0 : Float) } else { (4.0 : Float) }),
        @ui_dsl.cursor(
          if is_disabled {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
        @ui_dsl.opacity(if is_disabled { (0.5 : Float) } else { (1.0 : Float) }),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if !is_disabled && hovered.get() {
            if bordered {
              t.bg_surface_secondary
            } else {
              color_with_alpha(t.text_primary, b'\x0A')
            }
          } else if bordered {
            t.bg_surface
          } else {
            transparent_color()
          }
        }),
        @ui_dsl.animate(motion_color_transition()),
      ]),
      test_id?=hdr_tid,
      children=header_children,
    )
    if !is_disabled {
      let hov_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => hovered.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => hovered.set(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        header.id(),
        @ui_protocol.EventKind::PointerEnter,
        hov_hid,
      )
      @ui_protocol.emit_bind_event(
        header.id(),
        @ui_protocol.EventKind::PointerLeave,
        hov_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hov_hid) })
    }
    let _ = @ui_base.headless_button(header, item.title, disabled=is_disabled, on_press=fn() {
      if !is_disabled {
        toggle_panel(pid)
      }
    })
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
        label: Some(item.title),
        value: Some(if open_now { "expanded" } else { "collapsed" }),
        description: None,
        state_bits: Some(bits),
      })
    })
    let body_tid = match test_id {
      Some(prefix) => Some("\{prefix}-panel-\{pid}")
      None => Some("collapse-panel-\{pid}")
    }
    let content_tid = match test_id {
      Some(prefix) => Some("\{prefix}-content-\{pid}")
      None => Some("collapse-content-\{pid}")
    }
    let content_pad = match (bordered, arrow_placement) {
      (true, Left) =>
        @ui_protocol.Edge::only(top=10.0, right=14.0, bottom=14.0, left=38.0)
      (true, Right) =>
        @ui_protocol.Edge::only(top=10.0, right=14.0, bottom=14.0, left=14.0)
      (false, Left) =>
        @ui_protocol.Edge::only(top=2.0, right=8.0, bottom=14.0, left=28.0)
      (false, Right) =>
        @ui_protocol.Edge::only(top=2.0, right=8.0, bottom=14.0, left=4.0)
    }
    let init_open = tree_array_has(exp_sig.peek(), pid)
    let body_tr = @ui_protocol.Transition::Tween(
      duration_ms=240.0,
      easing=@ui_protocol.Easing::EaseInOut,
    )
    let content_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.w_fill(),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.pad_edge(content_pad),
      @ui_dsl.animate(body_tr),
      @ui_dsl.transform_dyn(fn() {
        if is_open() {
          @ui_protocol.Transform2D::identity()
        } else {
          @ui_protocol.Transform2D::translate(0.0, -4.0)
        }
      }),
    ]
    if bordered {
      content_props.push(
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      )
    }
    let inner_body = @ui_dsl.column(
      style=@ui_dsl.Style::of(content_props),
      test_id?=content_tid,
      children=[(item.content)()],
    )
    let measured_rect = @ui_dsl.use_node_rect(inner_body)
    let body_clip = @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=if init_open {
        @ui_protocol.Size::Auto
      } else {
        @ui_protocol.Size::Px(0.0)
      },
      opacity=if init_open { (1.0 : Float) } else { (0.0 : Float) },
      style=@ui_dsl.Style::of([
        @ui_dsl.clip_overflow(),
        @ui_dsl.pointer_events_none(enabled=!init_open),
        @ui_dsl.animate(body_tr),
      ]),
      test_id?=body_tid,
      children=[inner_body],
    )
    @ui_dsl.bind_layout_style(body_clip, fn() {
      let open_now = is_open()
      let target_h = if open_now {
        let mh = measured_rect.get().height
        if mh > (0.5 : Float) {
          @ui_protocol.Size::Px(mh)
        } else {
          @ui_protocol.Size::Auto
        }
      } else {
        @ui_protocol.Size::Px(0.0)
      }
      {
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Fill),
        height: Some(target_h),
      }
    })
    @ui_dsl.bind_visual_style(body_clip, fn() {
      let open_now = is_open()
      {
        ..@ui_protocol.VisualStyle::empty(),
        clip_overflow: Some(true),
        opacity: Some(if open_now { (1.0 : Float) } else { (0.0 : Float) }),
        pointer_events_none: Some(!open_now),
      }
    })
    let _ = @ui_reactive.use_effect(fn() {
      let open_now = is_open()
      @ui_protocol.emit_set_semantics(body_clip.id(), {
        role: Some(@ui_protocol.A11yRole::Group),
        label: Some(item.title),
        value: None,
        description: None,
        state_bits: Some(
          if open_now {
            @ui_protocol.A11Y_STATE_NONE
          } else {
            @ui_protocol.A11Y_STATE_HIDDEN
          },
        ),
      })
    })
    panels.push(
      @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[header, body_clip]),
    )
  }
  let root_props : Array[@ui_dsl.StyleProp] = [@ui_dsl.w_fill()]
  if bordered {
    root_props.push(@ui_dsl.clip_overflow())
    root_props.push(@ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }))
    root_props.push(@ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }))
    root_props.push(
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    )
  }
  @ui_dsl.column(style=@ui_dsl.Style::of(root_props), test_id?, children=panels)
}

///|
/// Non-interactive tiled watermark overlay (`pointer_events_none`) rendered cleanly over `children`.
pub fn watermark(
  content : String,
  children : Array[@ui_dsl.Node],
  font_size~ : Float = 14.0,
  opacity~ : Float = 0.10,
  rows~ : Int32 = 4,
  columns~ : Int32 = 3,
  gap_x~ : Float = 72.0,
  gap_y~ : Float = 56.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let row_count = if rows < 1 { 1 } else { rows }
  let col_count = if columns < 1 { 1 } else { columns }
  let grid_rows : Array[@ui_dsl.Node] = []
  for r in 0..<row_count {
    let row_cells : Array[@ui_dsl.Node] = []
    for _ in 0..<col_count {
      let mark = @ui_dsl.text(
        content,
        size=font_size,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_dsl.use_theme_peek().text_muted,
      )
      @ui_dsl.bind_text_style(mark, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      row_cells.push(mark)
    }
    let stagger_left : Float = if r % 2 == 1 { gap_x * 0.5 } else { 0.0 }
    grid_rows.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(gap_x),
          @ui_dsl.pad_edge(@ui_protocol.Edge::only(left=stagger_left)),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceAround),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=row_cells,
      ),
    )
  }
  let overlay_tid = test_id.map(fn(p) { "\{p}-overlay" })
  let wm_overlay = @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    top=0.0,
    right=0.0,
    bottom=0.0,
    left=0.0,
    z_index=10,
    style=@ui_dsl.Style::of([
      @ui_dsl.pointer_events_none(),
      @ui_dsl.opacity(opacity),
      @ui_dsl.gap(gap_y),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceAround),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.clip_overflow(),
    ]),
    test_id?=overlay_tid,
    children=grid_rows,
  )
  let all_children = children.copy()
  all_children.push(wm_overlay)
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.clip_overflow(),
      @ui_dsl.w_fill(),
    ]),
    test_id?,
    children=all_children,
  )
}
