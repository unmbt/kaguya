///|
/// Phase 19: High-frequency desktop productivity widgets with 120Hz Naive-UI-inspired
/// render-thread motion presets (`fade-in-scale-up`, `fade-in-height-expand`, `fade-down`,
/// `icon-switch`, spring micro-feedback), full Run-Once compliance, and dual light/dark theming.

///|
/// Naive UI `fade-in-scale-up` (200ms decelerate) for popovers, menus, color pickers, and badges.
pub fn motion_fade_in_scale_up() -> @ui_protocol.Transition {
  @ui_dsl.motion_fade_in_scale_up()
}

///|
/// Naive UI `fade-in-height-expand` / `fade-in-width-expand` (300ms standard) for
/// collapsible sidebars, tree branches, and alert dismissal.
pub fn motion_height_expand() -> @ui_protocol.Transition {
  @ui_dsl.motion_height_expand()
}

///|
/// Naive UI `fade-down` (260ms decelerate) for dropdowns, result views, empty states, and timelines.
pub fn motion_fade_down() -> @ui_protocol.Transition {
  @ui_dsl.motion_fade_down()
}

///|
/// Naive UI `icon-switch` (240ms standard) for chevron rotation, step indicators, and toggles.
pub fn motion_icon_switch() -> @ui_protocol.Transition {
  @ui_dsl.motion_icon_switch()
}

///|
/// Naive UI universal 300ms surface/border/color transition.
pub fn motion_color_transition() -> @ui_protocol.Transition {
  @ui_dsl.motion_color_transition()
}

///|
/// Crisp spring micro-interaction preset (220ms, light bounce) for active pills, swatches, and OTP cells.
pub fn motion_spring_pop() -> @ui_protocol.Transition {
  @ui_dsl.motion_spring_pop()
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
    @ui_dsl.bind_text_style(badge_text, fn() {
      let t = @ui_dsl.use_theme()
      let fg = match resolved_status() {
        Active => t.text_on_accent
        Done => t.success
        Error => t.danger
        Pending => t.text_secondary
      }
      {
        font_size: 12.0,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: fg,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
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
/// Circular or rounded avatar supporting a custom `image_node` slot (e.g. `@ui_image.image(...)`
/// without coupling `ui_widgets` to `ui_image`), raw RGBA image bytes, or automatic text initials
/// fallback, plus an optional online/presence status dot rendered unclipped on the outer wrapper.
pub fn avatar(
  name : String,
  image_node? : () -> @ui_dsl.Node,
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
  let inner : @ui_dsl.Node = match image_node {
    Some(render_img) => render_img()
    None =>
      match image_rgba {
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
  icon_node? : () -> @ui_dsl.Node,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  action_label? : String,
  on_action? : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let (emblem_box, glyph_sz, title_sz, desc_sz, pad_px) : (
    Float,
    Float,
    Float,
    Float,
    Float,
  ) = match size {
    Tiny => (36.0, 14.0, 13.0, 11.5, 14.0)
    Small => (44.0, 17.0, 14.0, 12.0, 20.0)
    Medium => (52.0, 20.0, 15.0, 13.0, 28.0)
    Large => (64.0, 24.0, 17.0, 14.0, 36.0)
  }
  let use_default_emblem = icon_text == "∅" ||
    icon_text == "[ ]" ||
    icon_text == "[]" ||
    icon_text.is_empty()
  let emblem_inner : @ui_dsl.Node = match icon_node {
    Some(render_ic) => render_ic()
    None =>
      if use_default_emblem {
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(emblem_box * (0.46 : Float)),
            @ui_dsl.h(emblem_box * (0.35 : Float)),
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
        let ic_txt = @ui_dsl.text(
          icon_text,
          size=glyph_sz,
          color=@ui_dsl.use_theme_peek().text_muted,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(ic_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: glyph_sz,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        ic_txt
      }
  }
  let title_node = @ui_dsl.text(
    title,
    size=title_sz,
    weight=@ui_protocol.FontWeight::SemiBold,
  )
  @ui_dsl.bind_text_style(title_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: title_sz,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let children : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(emblem_box),
        @ui_dsl.h(emblem_box),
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
      size=desc_sz,
      color=@ui_dsl.use_theme_peek().text_secondary,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(desc_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: desc_sz,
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
      button(lbl, variant=ButtonVariant::Primary, size~, on_click=fn() {
        if on_action is Some(cb) {
          cb()
        }
      }),
    )
  }
  let node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(pad_px),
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
  value_node? : () -> @ui_dsl.Node,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  trend? : String,
  trend_positive~ : Bool = true,
  subtitle~ : String = "",
  test_id? : String,
) -> @ui_dsl.Node {
  let pad_px : Float = match size {
    Tiny => 10.0
    Small => 12.0
    Medium => 16.0
    Large => 20.0
  }
  let val_sz : Float = match size {
    Tiny => 18.0
    Small => 20.0
    Medium => 24.0
    Large => 28.0
  }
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
  let val_el = match value_node {
    Some(vn) => vn()
    None =>
      @ui_dsl.text_dyn(value, size=val_sz, weight=@ui_protocol.FontWeight::Bold)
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
    val_el,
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
      @ui_dsl.pad(pad_px),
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
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  label_placement~ : String = "top",
  render_value? : (Int32, DescriptionItem) -> @ui_dsl.Node,
  bordered~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
  let pad_v : Float = match size {
    Tiny => 5.0
    Small => 7.0
    Medium => 9.0
    Large => 12.0
  }
  let col_count = if columns < 1 { 1 } else { columns }
  let tracks : Array[@ui_protocol.GridTrack] = []
  for _ in 0..<col_count {
    tracks.push(@ui_protocol.GridTrack::Fr(1.0))
  }
  let cells : Array[@ui_dsl.Node] = []
  for idx in 0..<items.length() {
    let item = items[idx]
    let cell_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.pad_xy(12.0, pad_v),
      @ui_dsl.gap(if label_placement == "left" { 8.0 } else { 3.0 }),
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
    let lbl_node = @ui_dsl.text(
      item.label,
      size=11.5,
      weight=@ui_protocol.FontWeight::Medium,
      color=@ui_dsl.use_theme_peek().text_muted,
    )
    @ui_dsl.bind_text_style(lbl_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.5,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let val_node = match render_value {
      Some(rv) => rv(idx, item)
      None => {
        let vn = @ui_dsl.text(
          item.value,
          size=13.5,
          color=@ui_dsl.use_theme_peek().text_primary,
        )
        @ui_dsl.bind_text_style(vn, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 13.5,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_primary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        vn
      }
    }
    if label_placement == "left" {
      cells.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of(cell_props),
          align=@ui_protocol.Align::Center,
          children=[lbl_node, val_node],
        ),
      )
    } else {
      cells.push(
        @ui_dsl.column(style=@ui_dsl.Style::of(cell_props), children=[
          lbl_node, val_node,
        ]),
      )
    }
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
    let title_txt = @ui_dsl.text(
      title,
      size=14.5,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=@ui_dsl.use_theme_peek().text_primary,
    )
    @ui_dsl.bind_text_style(title_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 14.5,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    wrapper_children.push(title_txt)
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
/// Placement of item content relative to the connector rail in `timeline`
/// (matches Naive UI `n-timeline item-placement="left" | "right"` plus `Alternate`).
#derive(Eq, Debug)
pub(all) enum TimelineItemPlacement {
  Left
  Right
  Alternate
}

///|
/// Size preset for `timeline` (`Medium` default or `Large`, matching Naive UI `n-timeline size`).
#derive(Eq, Debug)
pub(all) enum TimelineSize {
  Medium
  Large
}

///|
/// Event entry for `timeline`.
#derive(Eq, Debug)
pub(all) struct TimelineItem {
  title : String
  description : String
  timestamp : String
  tone : TimelineTone
  dashed : Bool
}

///|
/// Construct a `TimelineItem`.
pub fn TimelineItem::new(
  title~ : String,
  description~ : String = "",
  timestamp~ : String = "",
  tone~ : TimelineTone = TimelineTone::Default,
  dashed~ : Bool = false,
) -> TimelineItem {
  { title, description, timestamp, tone, dashed, }
}

///|
fn timeline_dashed_rail_vertical() -> @ui_dsl.Node {
  let segs : Array[@ui_dsl.Node] = []
  for _ in 0..<8 {
    segs.push(
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(2.0),
          @ui_dsl.h(4.0),
          @ui_dsl.radius(1.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
        ]),
      ),
    )
  }
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(2.0),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.min_height(@ui_protocol.Size::Px(22.0)),
      @ui_dsl.gap(4.0),
      @ui_dsl.clip_overflow(),
    ]),
    children=segs,
  )
}

///|
fn timeline_dashed_rail_horizontal() -> @ui_dsl.Node {
  let segs : Array[@ui_dsl.Node] = []
  for _ in 0..<18 {
    segs.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(5.0),
          @ui_dsl.h(2.0),
          @ui_dsl.radius(1.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
        ]),
      ),
    )
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.h(2.0),
      @ui_dsl.gap(4.0),
      @ui_dsl.clip_overflow(),
    ]),
    children=segs,
  )
}

///|
fn timeline_render_item(
  i : Int32,
  item : TimelineItem,
  has_prev : () -> Bool,
  has_next : () -> Bool,
  horizontal : Bool,
  placement : TimelineItemPlacement,
  size : TimelineSize,
  icon_size : Float?,
  dashed : Bool,
  render_icon : ((Int32, TimelineItem) -> @ui_dsl.Node)?,
  stagger_ms : Float,
  animate_entry : Bool,
) -> @ui_dsl.Node {
  let is_large = size == TimelineSize::Large
  let dot_sz : Float = match icon_size {
    Some(s) => s
    None => if is_large { (14.0 : Float) } else { (12.0 : Float) }
  }
  let title_sz : Float = if is_large { (15.0 : Float) } else { (14.0 : Float) }
  let desc_sz : Float = if is_large { (13.5 : Float) } else { (13.0 : Float) }
  let time_sz : Float = if is_large { (12.5 : Float) } else { (12.0 : Float) }
  let rail_col_w : Float = if dot_sz + (6.0 : Float) > (18.0 : Float) {
    dot_sz + (6.0 : Float)
  } else {
    (18.0 : Float)
  }
  let top_offset : Float = (4.0 : Float)
  let use_dashed = dashed || item.dashed
  let dot : @ui_dsl.Node = match render_icon {
    Some(ri) =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(dot_sz),
          @ui_dsl.h(dot_sz),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
        ]),
        children=[ri(i, item)],
      )
    None =>
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(dot_sz),
          @ui_dsl.h(dot_sz),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
          @ui_dsl.border_dyn(fn() {
            let t = @ui_dsl.use_theme()
            let c = match item.tone {
              Default => t.text_muted
              Info => t.info
              Success => t.success
              Warning => t.warning
              Danger => t.danger
            }
            ((2.0 : Float), c)
          }),
        ]),
      )
  }
  let body_align = match placement {
    Right => @ui_protocol.Align::End
    Alternate if i % 2 == 1 => @ui_protocol.Align::End
    _ => @ui_protocol.Align::Start
  }
  let text_align = match body_align {
    End => @ui_protocol.TextAlign::Right
    _ => @ui_protocol.TextAlign::Left
  }
  let body_children : Array[@ui_dsl.Node] = []
  if !item.title.is_empty() {
    let title_node = @ui_dsl.text(
      item.title,
      size=title_sz,
      weight=@ui_protocol.FontWeight::SemiBold,
      align=text_align,
    )
    @ui_dsl.bind_text_style(title_node, fn() {
      {
        font_size: title_sz,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: @ui_dsl.use_theme().text_primary,
        align: text_align,
        monospace: false,
      }
    })
    body_children.push(title_node)
  }
  if !item.description.is_empty() {
    let desc_node = @ui_dsl.text(
      item.description,
      size=desc_sz,
      color=@ui_dsl.use_theme_peek().text_secondary,
      align=text_align,
    )
    @ui_dsl.bind_text_style(desc_node, fn() {
      {
        font_size: desc_sz,
        weight: @ui_protocol.FontWeight::Regular,
        color: @ui_dsl.use_theme().text_secondary,
        align: text_align,
        monospace: false,
      }
    })
    body_children.push(desc_node)
  }
  if !item.timestamp.is_empty() {
    let time_node = @ui_dsl.text(
      item.timestamp,
      size=time_sz,
      color=@ui_dsl.use_theme_peek().text_muted,
      align=text_align,
    )
    @ui_dsl.bind_text_style(time_node, fn() {
      {
        font_size: time_sz,
        weight: @ui_protocol.FontWeight::Regular,
        color: @ui_dsl.use_theme().text_muted,
        align: text_align,
        monospace: false,
      }
    })
    body_children.push(time_node)
  }
  if horizontal {
    let next_rail = @ui_dsl.show(has_next, fn() {
      if use_dashed {
        timeline_dashed_rail_horizontal()
      } else {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.h(2.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
          ]),
        )
      }
    })
    let col = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.min_width(@ui_protocol.Size::Px(120.0)),
        @ui_dsl.gap(6.0),
      ]),
      children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=0.0,
          align=@ui_protocol.Align::Center,
          children=[dot, next_rail],
        ),
        @ui_dsl.column(
          gap=3.0,
          padding=@ui_protocol.Edge::only(right=12.0),
          children=body_children,
        ),
      ],
    )
    if animate_entry {
      @ui_dsl.animate_enter(
        col,
        from_opacity=0.0,
        from_tx=6.0,
        delay_ms=Float::from_int(i) * stagger_ms,
        transition=motion_fade_down(),
      )
    }
    return col
  }
  // Vertical rail: top stub connects flush from row y=0 down to `dot` (for i > 0)
  // and bottom line extends flush from bottom of `dot` all the way to row bottom (for i+1 < total),
  // eliminating any asymmetric gap above the next circle!
  let top_stub = @ui_dsl.show(
    has_prev,
    fallback=fn() {
      @ui_dsl.column(height=@ui_protocol.Size::Px(top_offset), children=[])
    },
    fn() {
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(2.0),
          @ui_dsl.h(top_offset),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
        ]),
      )
    },
  )
  let bottom_rail = @ui_dsl.show(has_next, fn() {
    if use_dashed {
      timeline_dashed_rail_vertical()
    } else {
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(2.0),
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.min_height(@ui_protocol.Size::Px(22.0)),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
        ]),
      )
    }
  })
  let rail_col = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(rail_col_w),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.gap(0.0),
    ]),
    children=[top_stub, dot, bottom_rail],
  )
  let body_col = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
      @ui_dsl.align(body_align),
      @ui_dsl.gap(3.0),
      @ui_dsl.pad_edge(@ui_protocol.Edge::only(bottom=14.0)),
    ]),
    children=body_children,
  )
  let row = match placement {
    Right =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(12.0),
          @ui_dsl.align(@ui_protocol.Align::Stretch),
        ]),
        children=[body_col, rail_col],
      )
    Alternate => {
      let spacer = @ui_dsl.column(flex_grow=1.0, children=[])
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(12.0),
          @ui_dsl.align(@ui_protocol.Align::Stretch),
        ]),
        children=if i % 2 == 0 {
          [spacer, rail_col, body_col]
        } else {
          [body_col, rail_col, spacer]
        },
      )
    }
    Left =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(12.0),
          @ui_dsl.align(@ui_protocol.Align::Stretch),
        ]),
        children=[rail_col, body_col],
      )
  }
  if animate_entry {
    @ui_dsl.animate_enter(
      row,
      from_opacity=0.0,
      from_ty=5.0,
      delay_ms=Float::from_int(i) * stagger_ms,
      transition=motion_fade_down(),
    )
  }
  row
}

///|
/// Vertical or `horizontal` timeline with Naive UI hollow semantic rings, `item_placement`
/// (`Left` / `Right` / `Alternate`), `size` (`Medium` / `Large`), `icon_size`, `dashed`
/// connector rail, custom `render_icon`, flush circle-to-circle rail alignment, and staggered
/// `fade-down` entry animations.
pub fn timeline(
  items : Array[TimelineItem],
  horizontal~ : Bool = false,
  alternate~ : Bool = false,
  item_placement? : TimelineItemPlacement,
  size~ : TimelineSize = TimelineSize::Medium,
  icon_size? : Float,
  dashed~ : Bool = false,
  render_icon? : (Int32, TimelineItem) -> @ui_dsl.Node,
  stagger_ms~ : Float = 35.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let eff_placement = match item_placement {
    Some(p) => p
    None =>
      if alternate {
        TimelineItemPlacement::Alternate
      } else {
        TimelineItemPlacement::Left
      }
  }
  let rows : Array[@ui_dsl.Node] = []
  let total = items.length()
  for i in 0..<total {
    let idx = i
    rows.push(
      timeline_render_item(
        idx,
        items[idx],
        fn() { idx > 0 },
        fn() { idx + 1 < total },
        horizontal,
        eff_placement,
        size,
        icon_size,
        dashed,
        render_icon,
        stagger_ms,
        true,
      ),
    )
  }
  if horizontal {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.gap(0.0),
        @ui_dsl.align(@ui_protocol.Align::Start),
      ]),
      test_id?,
      children=rows,
    )
  } else {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(0.0)]),
      test_id?,
      children=rows,
    )
  }
}

///|
/// Reactive incremental `timeline_reactive` backed by keyed `@ui_dsl.for_each`: appending
/// new stages mounts and animates ONLY the newly added items without flickering or remounting
/// existing stages, while dynamically extending the preceding item's connector rail.
pub fn timeline_reactive(
  items : () -> Array[TimelineItem],
  horizontal~ : Bool = false,
  item_placement~ : TimelineItemPlacement = TimelineItemPlacement::Left,
  size~ : TimelineSize = TimelineSize::Medium,
  icon_size? : Float,
  dashed~ : Bool = false,
  render_icon? : (Int32, TimelineItem) -> @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let indexed = fn() -> Array[(Int32, TimelineItem)] {
    let arr = items()
    let out : Array[(Int32, TimelineItem)] = []
    for i in 0..<arr.length() {
      out.push((i, arr[i]))
    }
    out
  }
  let list = @ui_dsl.for_each(
    indexed,
    key=fn(pair) { "\{pair.0}:\{pair.1.title}" },
    direction=if horizontal {
      @ui_protocol.Direction::Row
    } else {
      @ui_protocol.Direction::Column
    },
    gap=0.0,
    test_id?,
    fn(pair) {
      let (idx, item) = pair
      timeline_render_item(
        idx,
        item,
        fn() { idx > 0 },
        fn() { idx + 1 < items().length() },
        horizontal,
        item_placement,
        size,
        icon_size,
        dashed,
        render_icon,
        0.0,
        true,
      )
    },
  )
  @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.w_fill()]), children=[list])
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
#derive(Eq)
priv struct TreeVisRow {
  id : String
  label : String
  depth : Int32
  has_children : Bool
  is_exp : Bool
  is_match : Bool
  is_dim : Bool
}

///|
/// Checkbox check strategy for `tree_view` (matches Naive UI `n-tree check-strategy`).
#derive(Eq, Debug)
pub(all) enum TreeCheckStrategy {
  All
  Parent
  Child
}

///|
/// Checkbox placement for `tree_view` (`Left` or `Right`, matching Naive UI `checkbox-placement`).
#derive(Eq, Debug)
pub(all) enum TreeCheckboxPlacement {
  Left
  Right
}

///|
/// Drop target position for `tree_view(draggable=true)` (matches Naive UI `TreeDropInfo.dropPosition`).
#derive(Eq, Debug)
pub(all) enum TreeDropPosition {
  Before
  Inside
  After
}

///|
fn tree_folder_icon(is_open : Bool, is_folder : Bool) -> @ui_dsl.Node {
  let glyph = if is_folder {
    if is_open {
      "📂"
    } else {
      "📁"
    }
  } else {
    "📄"
  }
  @ui_dsl.text(glyph, size=13.0)
}

///|
/// Node click override behavior for `tree_view` and `tree_select`
/// (Naive UI `override-default-node-click-behavior`).
#derive(Eq, Debug)
pub(all) enum TreeClickBehavior {
  Default
  ToggleExpand
  ToggleCheck
  ToggleSelect
  Ignore
}

///|
/// Full Naive UI-aligned desktop tree explorer (`n-tree` parity) supporting:
/// - Reactive `items_signal` + async lazy loading (`on_load` + `loading_ids` inline spinner)
/// - Single and `multiple` selection (`selected_keys` / `on_select_multiple`), `selectable`
/// - Tri-state `checkable` checkboxes with `cascade`, `check_strategy` (`All`/`Parent`/`Child`),
///   `checkbox_placement` (`Left`/`Right`), and `checkbox_disabled_ids`
/// - `disabled_ids`, `block_line`, `block_node`, `show_line`, `expand_on_click`, `default_expand_all`, `ellipsis`
/// - Built-in `file_tree=true` folder/file icons + custom `render_prefix`/`render_suffix`/`render_switcher_icon`
/// - `override_default_node_click_behavior` hook
/// - Search `filter_query` with automatic ancestor expansion & `show_irrelevant_nodes`
/// - Drag-and-drop node reordering (`draggable=true` + `on_drop`) & right-click `on_context_menu`.
pub fn tree_view(
  items : Array[@ui_base.HeadlessTreeItem],
  items_signal? : @ui_reactive.Signal[Array[@ui_base.HeadlessTreeItem]],
  loading_ids? : @ui_reactive.Signal[Array[String]],
  selected? : @ui_reactive.Signal[String],
  multiple~ : Bool = false,
  selected_keys? : @ui_reactive.Signal[Array[String]],
  selectable~ : Bool = true,
  expanded? : @ui_reactive.Signal[Array[String]],
  default_expand_all~ : Bool = false,
  label~ : String = "Tree",
  indent_px~ : Float = 16.0,
  show_line~ : Bool = false,
  block_line~ : Bool = false,
  block_node~ : Bool = false,
  expand_on_click~ : Bool = false,
  ellipsis~ : Bool = false,
  file_tree~ : Bool = false,
  disabled_ids~ : Array[String] = [],
  checkbox_disabled_ids~ : Array[String] = [],
  prefix_icon? : (String) -> @ui_dsl.Node,
  suffix_node? : (String) -> @ui_dsl.Node,
  render_prefix? : (@ui_base.HeadlessTreeItem, Bool) -> @ui_dsl.Node,
  render_suffix? : (@ui_base.HeadlessTreeItem, Bool) -> @ui_dsl.Node,
  render_switcher_icon? : (Bool) -> @ui_dsl.Node,
  override_default_node_click_behavior? : (@ui_base.HeadlessTreeItem) -> TreeClickBehavior,
  on_context_menu? : (String) -> Unit,
  on_load? : (String) -> Unit,
  checkable~ : Bool = false,
  cascade~ : Bool = true,
  cascade_signal? : @ui_reactive.Signal[Bool],
  check_strategy~ : TreeCheckStrategy = TreeCheckStrategy::Child,
  check_strategy_signal? : @ui_reactive.Signal[TreeCheckStrategy],
  checkbox_placement~ : TreeCheckboxPlacement = TreeCheckboxPlacement::Left,
  checked? : @ui_reactive.Signal[Array[String]],
  on_check~ : (Array[String]) -> Unit = fn(_) {  },
  filter_query? : @ui_reactive.Signal[String],
  show_irrelevant_nodes~ : Bool = false,
  draggable~ : Bool = false,
  on_drop? : (String, String, TreeDropPosition) -> Unit,
  on_select? : (String) -> Unit,
  on_select_multiple? : (Array[String]) -> Unit,
  on_toggle_expand? : (String, Bool) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let get_cascade = fn() -> Bool {
    match cascade_signal {
      Some(s) => s.get()
      None => cascade
    }
  }
  let peek_cascade = fn() -> Bool {
    match cascade_signal {
      Some(s) => s.peek()
      None => cascade
    }
  }
  let get_strategy = fn() -> TreeCheckStrategy {
    match check_strategy_signal {
      Some(s) => s.get()
      None => check_strategy
    }
  }
  let peek_strategy = fn() -> TreeCheckStrategy {
    match check_strategy_signal {
      Some(s) => s.peek()
      None => check_strategy
    }
  }
  let get_items = fn() -> Array[@ui_base.HeadlessTreeItem] {
    match items_signal {
      Some(s) => s.get()
      None => items
    }
  }
  let peek_items = fn() -> Array[@ui_base.HeadlessTreeItem] {
    match items_signal {
      Some(s) => s.peek()
      None => items
    }
  }
  let init_items = peek_items()
  let checked_sig = match checked {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let multi_sel_sig = match selected_keys {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let exp_sig : @ui_reactive.Signal[Array[String]] = match expanded {
    Some(s) => s
    None => {
      let init_exp : Array[String] = []
      if default_expand_all {
        for it in init_items {
          if it.has_children {
            init_exp.push(it.id)
          }
        }
      }
      @ui_reactive.use_signal(init_exp)
    }
  }
  let dragging_id : @ui_reactive.Signal[String?] = @ui_reactive.use_signal(None)
  let drop_target_id : @ui_reactive.Signal[String?] = @ui_reactive.use_signal(
    None,
  )
  let eff_expand_on_click = expand_on_click || file_tree
  let eff_block_line = block_line || block_node || file_tree

  let is_loading_id = fn(id : String) -> Bool {
    match loading_ids {
      Some(ls) => tree_array_has(ls.get(), id)
      None => false
    }
  }
  let check_state_of = fn(arr : Array[String], id : String) -> TreeCheckState {
    if !get_cascade() {
      return if tree_array_has(arr, id) {
        TreeCheckState::Checked
      } else {
        TreeCheckState::Unchecked
      }
    }
    let cur_items = peek_items()
    let leaves_map = tree_descendant_leaves_map(cur_items)
    let leaves = match leaves_map.get(id) {
      Some(l) => l
      None => []
    }
    if leaves.is_empty() {
      if tree_array_has(arr, id) {
        TreeCheckState::Checked
      } else {
        TreeCheckState::Unchecked
      }
    } else if get_strategy() == TreeCheckStrategy::Parent &&
      tree_array_has(arr, id) {
      TreeCheckState::Checked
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
    if disabled_ids.contains(id) || checkbox_disabled_ids.contains(id) {
      return
    }
    let cur = checked_sig.peek()
    let cur_items = peek_items()
    let leaves_map = tree_descendant_leaves_map(cur_items)
    let leaves = match leaves_map.get(id) {
      Some(l) => l
      None => []
    }
    if !peek_cascade() || leaves.is_empty() {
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
      let all_desc : Array[String] = []
      for i in 0..<cur_items.length() {
        if cur_items[i].id == id {
          let base_d = cur_items[i].depth
          let mut j = i + 1
          while j < cur_items.length() && cur_items[j].depth > base_d {
            all_desc.push(cur_items[j].id)
            j += 1
          }
          break
        }
      }
      let next : Array[String] = []
      if cur_state == TreeCheckState::Checked {
        for x in cur {
          if x != id && !tree_array_has(all_desc, x) {
            next.push(x)
          }
        }
      } else {
        for x in cur {
          if x != id {
            next.push(x)
          }
        }
        match peek_strategy() {
          TreeCheckStrategy::Parent => next.push(id)
          TreeCheckStrategy::Child =>
            for leaf_id in leaves {
              if !disabled_ids.contains(leaf_id) &&
                !checkbox_disabled_ids.contains(leaf_id) &&
                !tree_array_has(next, leaf_id) {
                next.push(leaf_id)
              }
            }
          TreeCheckStrategy::All => {
            if !tree_array_has(next, id) {
              next.push(id)
            }
            for leaf_id in leaves {
              if !disabled_ids.contains(leaf_id) &&
                !checkbox_disabled_ids.contains(leaf_id) &&
                !tree_array_has(next, leaf_id) {
                next.push(leaf_id)
              }
            }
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
    is_dimmed : () -> Bool,
  ) -> @ui_dsl.Node {
    let hovered = @ui_reactive.use_signal(false)
    let left_pad : Float = 8.0 + Float::from_int(item.depth) * indent_px
    let item_id = item.id
    let is_dis = disabled_ids.contains(item_id)
    let is_chk_dis = is_dis || checkbox_disabled_ids.contains(item_id)
    let chevron = if item.has_children {
      @ui_dsl.show(
        fn() { is_loading_id(item_id) },
        fallback=fn() {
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
          match render_switcher_icon {
            Some(rsi) =>
              @ui_dsl.show(
                fn() { is_expanded() },
                fallback=fn() { rsi(false) },
                fn() { rsi(true) },
              )
            None =>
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
          }
        },
        fn() { spinner(size=SpinnerSize::Sm) },
      )
    } else {
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(16.0),
          @ui_dsl.h(16.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
        ]),
        children=if file_tree {
          []
        } else {
          [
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
          ]
        },
      )
    }
    let lbl = @ui_dsl.text(
      item.label,
      size=13.0,
      overflow=if ellipsis {
        @ui_protocol.TextOverflow::Ellipsis
      } else {
        @ui_protocol.TextOverflow::Clip
      },
    )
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
        color: if is_dis {
          t.text_muted
        } else if matched || sel {
          t.accent_primary
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let make_checkbox = fn() -> @ui_dsl.Node {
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
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(
            if is_chk_dis {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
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
        opacity?=if is_chk_dis { Some((0.45 : Float)) } else { None },
        test_id="tree-check-\{item_id}",
        children=[check_mark],
      )
      @ui_base.headless_button(
        chk_box,
        "Toggle \{item.label}",
        disabled=is_chk_dis,
        on_press=fn() { toggle_checked(item_id) },
      )
    }
    let row_children : Array[@ui_dsl.Node] = []
    if show_line && item.depth > 0 {
      row_children.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(1.0),
            @ui_dsl.h(18.0),
            @ui_dsl.flex_shrink(0.0),
            @ui_dsl.bg_dyn(fn() {
              color_with_alpha(@ui_dsl.use_theme().border_subtle, b'\xB0')
            }),
          ]),
        ),
      )
    }
    row_children.push(chevron)
    if checkable && checkbox_placement == TreeCheckboxPlacement::Left {
      row_children.push(make_checkbox())
    }
    if render_prefix is Some(rp) {
      row_children.push(
        @ui_dsl.show(
          fn() { is_expanded() },
          fallback=fn() { rp(item, false) },
          fn() { rp(item, true) },
        ),
      )
    } else if prefix_icon is Some(pi) {
      row_children.push(pi(item.id))
    } else if file_tree {
      row_children.push(
        @ui_dsl.show(
          fn() { is_expanded() },
          fallback=fn() { tree_folder_icon(false, item.has_children) },
          fn() { tree_folder_icon(true, item.has_children) },
        ),
      )
    }
    let has_right_slot = render_suffix is Some(_) ||
      suffix_node is Some(_) ||
      (checkable && checkbox_placement == TreeCheckboxPlacement::Right)
    if has_right_slot || eff_block_line || ellipsis {
      row_children.push(
        @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
          lbl,
        ]),
      )
    } else {
      row_children.push(lbl)
    }
    if render_suffix is Some(rs) {
      row_children.push(
        @ui_dsl.show(
          fn() { is_expanded() },
          fallback=fn() { rs(item, false) },
          fn() { rs(item, true) },
        ),
      )
    } else if suffix_node is Some(sn) {
      row_children.push(sn(item.id))
    }
    if checkable && checkbox_placement == TreeCheckboxPlacement::Right {
      row_children.push(make_checkbox())
    }
    let row_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.w_fill(),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=5.0, right=10.0, bottom=5.0, left=left_pad),
      ),
      @ui_dsl.gap(6.0),
      @ui_dsl.radius(if eff_block_line { (4.0 : Float) } else { (6.0 : Float) }),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.cursor(
        if is_dis {
          @ui_protocol.CursorIcon::NotAllowed
        } else if draggable {
          @ui_protocol.CursorIcon::Grab
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.animate_layout(),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_dis {
          transparent_color()
        } else if drop_target_id.get() == Some(item_id) {
          color_with_alpha(t.accent_primary, b'\x30')
        } else if is_selected() {
          color_with_alpha(t.accent_primary, b'\x22')
        } else if is_matched() {
          color_with_alpha(t.accent_primary, b'\x12')
        } else if hovered.get() {
          t.bg_surface_secondary
        } else {
          transparent_color()
        }
      }),
      @ui_dsl.opacity_dyn(fn() {
        if is_dis {
          (0.45 : Float)
        } else if is_dimmed() {
          (0.48 : Float)
        } else {
          (1.0 : Float)
        }
      }),
    ]
    let row_node = @ui_dsl.row(
      style=@ui_dsl.Style::of(row_props),
      test_id="tree-node-\{item.id}",
      children=row_children,
    )
    let enter_hid = @ui_protocol.register_handler(fn(_) {
      hovered.set(true)
      if draggable && dragging_id.peek() is Some(drag_id) && drag_id != item_id {
        drop_target_id.set(Some(item_id))
      }
    })
    let leave_hid = @ui_protocol.register_handler(fn(_) {
      hovered.set(false)
      if drop_target_id.peek() == Some(item_id) {
        drop_target_id.set(None)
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
    if draggable && !is_dis {
      let drag_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerDown,
            button=b'\x00',
            ..
          ) => dragging_id.set(Some(item_id))
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerUp,
            button=b'\x00',
            ..
          ) => {
            if dragging_id.peek() is Some(src_id) {
              if drop_target_id.peek() is Some(dst_id) && src_id != dst_id {
                if on_drop is Some(cb) {
                  cb(src_id, dst_id, TreeDropPosition::Inside)
                }
              }
            }
            dragging_id.set(None)
            drop_target_id.set(None)
          }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        row_node.id(),
        @ui_protocol.EventKind::PointerDown,
        drag_hid,
      )
      @ui_protocol.emit_bind_event(
        row_node.id(),
        @ui_protocol.EventKind::PointerUp,
        drag_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(drag_hid) })
    }
    if on_context_menu is Some(cb) && !is_dis {
      let ctx_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerUp,
            button=b'\x02',
            ..
          ) {
          cb(item_id)
        }
      })
      @ui_protocol.emit_bind_event(
        row_node.id(),
        @ui_protocol.EventKind::PointerUp,
        ctx_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(ctx_hid) })
    }
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(enter_hid)
      @ui_protocol.unregister_handler(leave_hid)
    })
    row_node
  }

  let wrapped_toggle : ((String, Bool) -> Unit)? = match
    (on_toggle_expand, on_load) {
    (None, None) => None
    _ =>
      Some(fn(id, exp) {
        if exp {
          if on_load is Some(loader) {
            loader(id)
          }
        }
        if on_toggle_expand is Some(cb) {
          cb(id, exp)
        }
      })
  }
  let wrapped_select : ((String) -> Unit)? = if disabled_ids.is_empty() {
    on_select
  } else {
    Some(fn(id) {
      if !disabled_ids.contains(id) {
        if on_select is Some(cb) {
          cb(id)
        }
      }
    })
  }

  let use_dynamic_mode = items_signal is Some(_) ||
    filter_query is Some(_) ||
    multiple ||
    draggable ||
    eff_expand_on_click ||
    !selectable ||
    default_expand_all ||
    override_default_node_click_behavior is Some(_) ||
    cascade_signal is Some(_) ||
    check_strategy_signal is Some(_)
  if !use_dynamic_mode {
    return @ui_base.headless_tree(
      items,
      selected?,
      expanded=exp_sig,
      disabled_ids~,
      label~,
      on_select?=wrapped_select,
      on_toggle_expand?=wrapped_toggle,
      test_id?,
      render_item=fn(item, is_selected, is_expanded) {
        render_row(item, is_selected, is_expanded, fn() { false }, fn() {
          false
        })
      },
    )
  }

  let sel_sig = match selected {
    Some(s) => s
    None =>
      @ui_reactive.use_signal(
        if init_items.length() > 0 {
          init_items[0].id
        } else {
          ""
        },
      )
  }
  let set_expanded = fn(id : String, expand : Bool) {
    if disabled_ids.contains(id) {
      return
    }
    let cur = exp_sig.peek()
    let already = tree_array_has(cur, id)
    if expand && !already {
      let next = cur.copy()
      next.push(id)
      exp_sig.set(next)
      if on_load is Some(loader) {
        loader(id)
      }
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
  let toggle_select = fn(tid : String) {
    if !selectable || disabled_ids.contains(tid) {
      return
    }
    if multiple {
      let cur = multi_sel_sig.peek()
      let next : Array[String] = []
      let mut found = false
      for k in cur {
        if k == tid {
          found = true
        } else {
          next.push(k)
        }
      }
      if !found {
        next.push(tid)
      }
      multi_sel_sig.set(next)
      if on_select_multiple is Some(cb) {
        cb(next)
      }
    }
    sel_sig.set(tid)
    if on_select is Some(cb) {
      cb(tid)
    }
  }
  let visible_items_memo = @ui_reactive.use_memo(fn() {
    let cur_items = get_items()
    let m = cur_items.length()
    let cur_exp = exp_sig.get()
    let q = match filter_query {
      Some(qs) => qs.get().trim().to_lower()
      None => ""
    }
    let stack : Array[(Int32, Int32, String)] = []
    let anc_ids : Array[Array[String]] = Array(capacity=m)
    let anc_idx : Array[Array[Int32]] = Array(capacity=m)
    for idx in 0..<m {
      let it = cur_items[idx]
      while stack.length() > 0 && stack[stack.length() - 1].0 >= it.depth {
        let _ = stack.pop()
      }
      let a_s : Array[String] = Array(capacity=stack.length())
      let a_i : Array[Int32] = Array(capacity=stack.length())
      for entry in stack {
        a_i.push(entry.1)
        a_s.push(entry.2)
      }
      anc_ids.push(a_s)
      anc_idx.push(a_i)
      stack.push((it.depth, idx, it.id))
    }
    let direct : Array[Bool] = Array::make(m, false)
    let keep_vis : Array[Bool] = Array::make(m, false)
    let forced_exp : Array[Bool] = Array::make(m, false)
    if q.length() > 0 {
      for i in 0..<m {
        if cur_items[i].label.to_lower().contains(q) {
          direct[i] = true
          keep_vis[i] = true
          for ai in anc_idx[i] {
            keep_vis[ai] = true
            forced_exp[ai] = true
          }
        }
      }
    }
    let out : Array[TreeVisRow] = []
    for i in 0..<m {
      let it = cur_items[i]
      let anc_open = {
        let mut ok = true
        for aid in anc_ids[i] {
          if !tree_array_has(cur_exp, aid) && !(q.length() > 0 && keep_vis[i]) {
            ok = false
            break
          }
        }
        ok
      }
      let show_row = if q.length() > 0 {
        if show_irrelevant_nodes {
          anc_open || keep_vis[i]
        } else {
          keep_vis[i]
        }
      } else {
        anc_open
      }
      if show_row {
        let is_exp_now = forced_exp[i] || tree_array_has(cur_exp, it.id)
        let is_dim = q.length() > 0 && show_irrelevant_nodes && !direct[i]
        out.push({
          id: it.id,
          label: it.label,
          depth: it.depth,
          has_children: it.has_children,
          is_exp: is_exp_now,
          is_match: direct[i],
          is_dim,
        })
      }
    }
    out
  })
  let list_node = @ui_dsl.for_each_reactive(
    fn() { visible_items_memo.get() },
    key=fn(entry) { entry.id },
    fn(tid, entry_memo) {
      let r0 = entry_memo.peek()
      let item : @ui_base.HeadlessTreeItem = {
        id: r0.id,
        label: r0.label,
        depth: r0.depth,
        has_children: r0.has_children,
      }
      let is_dis = disabled_ids.contains(tid)
      let is_sel_fn = fn() -> Bool {
        if !selectable {
          false
        } else if multiple {
          tree_array_has(multi_sel_sig.get(), tid)
        } else {
          sel_sig.get() == tid
        }
      }
      let is_exp_fn = fn() -> Bool { entry_memo.get().is_exp }
      let is_match_fn = fn() -> Bool { entry_memo.get().is_match }
      let is_dim_fn = fn() -> Bool { entry_memo.get().is_dim }
      let node = render_row(item, is_sel_fn, is_exp_fn, is_match_fn, is_dim_fn)
      let _ = @ui_reactive.use_effect(fn() {
        let is_sel = is_sel_fn()
        let is_exp = is_exp_fn()
        let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
        if is_dis {
          bits = bits | @ui_protocol.A11Y_STATE_DISABLED
        }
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
      if !is_dis {
        let handler = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => {
              let behavior = match override_default_node_click_behavior {
                Some(ov) => ov(item)
                None => TreeClickBehavior::Default
              }
              match behavior {
                TreeClickBehavior::ToggleExpand =>
                  if item.has_children {
                    set_expanded(tid, !tree_array_has(exp_sig.peek(), tid))
                  }
                TreeClickBehavior::ToggleCheck =>
                  if checkable {
                    toggle_checked(tid)
                  }
                TreeClickBehavior::ToggleSelect => toggle_select(tid)
                TreeClickBehavior::Ignore => ()
                TreeClickBehavior::Default => {
                  toggle_select(tid)
                  if item.has_children {
                    set_expanded(tid, !tree_array_has(exp_sig.peek(), tid))
                  }
                }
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
              } else if key_code == @ui_protocol.KEY_ENTER ||
                key_code == @ui_protocol.KEY_SPACE {
                toggle_select(tid)
                if item.has_children {
                  set_expanded(tid, !tree_array_has(exp_sig.peek(), tid))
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
      }
      node
    },
    gap=2.0,
  )
  let root = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(2.0)]),
    test_id?,
    children=[list_node],
  )
  @ui_protocol.emit_set_semantics(root.id(), {
    role: Some(@ui_protocol.A11yRole::List),
    label: Some(label),
    value: None,
    description: None,
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  root
}

///|
fn tree_select_path_label(
  items : Array[@ui_base.HeadlessTreeItem],
  target_id : String,
  show_path : Bool,
  separator : String,
) -> String {
  let stack : Array[(Int32, String)] = []
  for it in items {
    while stack.length() > 0 && stack[stack.length() - 1].0 >= it.depth {
      let _ = stack.pop()
    }
    stack.push((it.depth, it.label))
    if it.id == target_id {
      if !show_path {
        return it.label
      }
      let buf = StringBuilder()
      for i in 0..<stack.length() {
        if i > 0 {
          buf.write_string(separator)
        }
        buf.write_string(stack[i].1)
      }
      return buf.to_string()
    }
  }
  target_id
}

///|
/// Full Naive UI-aligned TreeSelect (`n-tree-select`, `A11yRole::ComboBox`) combining
/// a dropdown combobox trigger with an embedded `tree_view` supporting:
/// - Single & `multiple` selection (`selected` / `selected_keys`) with removable tag chips & `max_tag_count`
/// - `checkable` + `cascade` + `check_strategy` (`All`/`Parent`/`Child`, static or reactive `check_strategy_signal`)
/// - `filterable` live tree search, `show_path` + `separator`, `show_line`, `file_tree`
/// - Async lazy loading (`items_signal` + `loading_ids` + `on_load`)
/// - `disabled`, `disabled_ids`, `checkbox_disabled_ids`, `clearable`, `size`, `status`
/// - `action` footer slot, `render_prefix`/`render_suffix`, and `override_default_node_click_behavior`.
pub fn tree_select(
  selected : @ui_reactive.Signal[String],
  items : Array[@ui_base.HeadlessTreeItem],
  items_signal? : @ui_reactive.Signal[Array[@ui_base.HeadlessTreeItem]],
  loading_ids? : @ui_reactive.Signal[Array[String]],
  selected_keys? : @ui_reactive.Signal[Array[String]],
  multiple~ : Bool = false,
  checkable~ : Bool = false,
  cascade~ : Bool = false,
  cascade_signal? : @ui_reactive.Signal[Bool],
  check_strategy~ : TreeCheckStrategy = TreeCheckStrategy::All,
  check_strategy_signal? : @ui_reactive.Signal[TreeCheckStrategy],
  show_path~ : Bool = false,
  separator~ : String = " / ",
  show_line~ : Bool = false,
  file_tree~ : Bool = false,
  filterable~ : Bool = false,
  clearable~ : Bool = true,
  default_expand_all~ : Bool = false,
  expanded? : @ui_reactive.Signal[Array[String]],
  max_tag_count? : Int32,
  disabled~ : Bool = false,
  disabled_ids~ : Array[String] = [],
  checkbox_disabled_ids~ : Array[String] = [],
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  placeholder~ : String = "Please select...",
  width~ : Float = 260.0,
  action? : () -> @ui_dsl.Node,
  render_prefix? : (@ui_base.HeadlessTreeItem, Bool) -> @ui_dsl.Node,
  render_suffix? : (@ui_base.HeadlessTreeItem, Bool) -> @ui_dsl.Node,
  override_default_node_click_behavior? : (@ui_base.HeadlessTreeItem) -> TreeClickBehavior,
  on_load? : (String) -> Unit,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
  on_change_multiple? : (Array[String]) -> Unit,
) -> @ui_dsl.Node {
  let (eff_size, eff_status, disabled) = resolve_form_control(
    size, status, disabled,
  )
  let base_tid = match test_id {
    Some(tid) => tid
    None => "tree-select"
  }
  let get_items = fn() -> Array[@ui_base.HeadlessTreeItem] {
    match items_signal {
      Some(s) => s.get()
      None => items
    }
  }
  let multi_sig : @ui_reactive.Signal[Array[String]] = match selected_keys {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let is_multi_mode = multiple || checkable
  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let filter_q = @ui_reactive.use_signal("")
  let box_w = if width < (140.0 : Float) { (140.0 : Float) } else { width }
  let t0 = @ui_dsl.use_theme_peek()
  let has_selection = fn() -> Bool {
    if is_multi_mode {
      !multi_sig.get().is_empty()
    } else {
      !selected.get().is_empty()
    }
  }
  let display_single = fn() -> String {
    let cur = selected.get()
    if cur.is_empty() {
      placeholder
    } else {
      tree_select_path_label(get_items(), cur, show_path, separator)
    }
  }
  let trig_content : @ui_dsl.Node = if is_multi_mode {
    let chips = @ui_dsl.for_each(
      fn() {
        let all_k = multi_sig.get()
        match max_tag_count {
          Some(lim) if lim >= 0 && all_k.length() > lim => {
            let out : Array[String] = []
            for i in 0..<lim {
              out.push(all_k[i])
            }
            out
          }
          _ => all_k
        }
      },
      key=fn(k) { k },
      direction=@ui_protocol.Direction::Row,
      gap=4.0,
      cross_gap=4.0,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      width=@ui_protocol.Size::Fill,
      fn(k) {
        let chip_lbl = @ui_dsl.text_dyn(
          fn() { tree_select_path_label(get_items(), k, show_path, separator) },
          size=11.5,
          color=t0.text_primary,
        )
        let rm_txt = @ui_dsl.text("×", size=11.5, color=t0.text_muted)
        let rm_btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(14.0),
            @ui_dsl.h(14.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          children=[rm_txt],
        )
        let _ = @ui_base.headless_button(rm_btn, "Remove \{k}", disabled~, on_press=fn() {
          let next : Array[String] = []
          for cur_k in multi_sig.peek() {
            if cur_k != k {
              next.push(cur_k)
            }
          }
          multi_sig.set(next)
          if on_change_multiple is Some(cb) {
            cb(next)
          }
        })
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(6.0, 2.0),
            @ui_dsl.gap(4.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
            }),
          ]),
          children=[chip_lbl, rm_btn],
        )
      },
    )
    let overflow_badge = @ui_dsl.show(
      fn() {
        match max_tag_count {
          Some(lim) if lim >= 0 => multi_sig.get().length() > lim
          _ => false
        }
      },
      fn() {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(6.0, 2.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          children=[
            @ui_dsl.text_dyn(
              fn() {
                let lim = max_tag_count.unwrap_or(0)
                "+\{multi_sig.get().length() - lim}"
              },
              size=11.5,
              color=t0.text_secondary,
            ),
          ],
        )
      },
    )
    let ph_node = @ui_dsl.show(fn() { multi_sig.get().is_empty() }, fn() {
      @ui_dsl.text(placeholder, size=13.5, color=t0.text_muted)
    })
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
        @ui_dsl.gap(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
      ]),
      children=[ph_node, chips, overflow_badge],
    )
  } else {
    let trig_lbl = @ui_dsl.text_dyn(
      display_single,
      size=13.5,
      color=t0.text_primary,
      overflow=@ui_protocol.TextOverflow::Ellipsis,
    )
    @ui_dsl.bind_text_style(trig_lbl, fn() {
      let t = @ui_dsl.use_theme()
      let empty = selected.get().is_empty()
      {
        font_size: 13.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: if empty {
          t.text_muted
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
      trig_lbl,
    ])
  }
  let clear_node = @ui_dsl.show(
    fn() { clearable && !disabled && has_selection() },
    fn() {
      let clr_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t0.text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      let clr_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id="\{base_tid}-clear",
        children=[clr_txt],
      )
      let clr_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) {
          selected.set("")
          on_change("")
          multi_sig.set([])
          if on_change_multiple is Some(cb) {
            cb([])
          }
        }
      })
      @ui_protocol.emit_bind_event(
        clr_btn.id(),
        @ui_protocol.EventKind::Click,
        clr_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(clr_hid) })
      clr_btn
    },
  )
  let chevron = @ui_dsl.text_dyn(
    fn() { if open.get() { "▴" } else { "▾" } },
    size=12.0,
    color=t0.text_muted,
  )
  let trig_h = eff_size.height(t0)
  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(box_w),
      @ui_dsl.min_height(@ui_protocol.Size::Px(trig_h)),
      @ui_dsl.pad_xy(10.0, 4.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.animate(motion_color_transition()),
    ]),
    test_id="\{base_tid}-trigger",
    children=[trig_content, clear_node, chevron],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_active = !disabled && (open.get() || focused.get())
    let is_hov = !disabled && hovered.get()
    let (bc, ring_c) = match eff_status() {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (
          if disabled {
            t.border
          } else if is_active {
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
      border_width: Some((1.0 : Float)),
      border_color: Some(bc),
      shadow: Some(fw_focus_glow(ring_c, is_active)),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })
  if !disabled {
    let trig_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) => {
          let next_open = !open.peek()
          if next_open {
            filter_q.set("")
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
            open.set(!open.peek())
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            open.set(false)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      trig_hid,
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
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(trig_hid) })
  }
  let wrapper = @ui_dsl.column(width=@ui_protocol.Size::Px(box_w), test_id?, children=[
    trigger,
  ])
  let trig_rect = @ui_dsl.use_node_rect(wrapper)
  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=699,
      test_id="\{base_tid}-backdrop",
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
  let popover_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=fw_popup_exit_transition(),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      let panel_kids : Array[@ui_dsl.Node] = []
      if filterable {
        panel_kids.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::all(6.0),
            children=[
              text_input(
                filter_q,
                placeholder="Search tree...",
                size=InputSize::Small,
                width=@ui_protocol.Size::Fill,
                test_id="\{base_tid}-search",
              ),
            ],
          ),
        )
      }
      let embedded_tree = tree_view(
        items,
        items_signal?,
        loading_ids?,
        selected?=if is_multi_mode { None } else { Some(selected) },
        multiple=multiple && !checkable,
        selected_keys?=if multiple && !checkable {
          Some(multi_sig)
        } else {
          None
        },
        selectable=!checkable,
        expanded?,
        default_expand_all~,
        show_line~,
        block_line=true,
        file_tree~,
        disabled_ids~,
        checkbox_disabled_ids~,
        render_prefix?,
        render_suffix?,
        override_default_node_click_behavior?,
        on_load?,
        checkable~,
        cascade~,
        cascade_signal?,
        check_strategy~,
        check_strategy_signal?,
        checked?=if checkable { Some(multi_sig) } else { None },
        on_check=fn(keys) { if on_change_multiple is Some(cb) { cb(keys) } },
        filter_query?=if filterable { Some(filter_q) } else { None },
        on_select=fn(id) {
          if !is_multi_mode {
            selected.set(id)
            on_change(id)
            open.set(false)
          }
        },
        on_select_multiple?=on_change_multiple,
        test_id="\{base_tid}-tree",
      )
      panel_kids.push(
        @ui_dsl.scroll_container(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(220.0),
          children=[
            @ui_dsl.column(
              width=@ui_protocol.Size::Fill,
              padding=@ui_protocol.Edge::all(4.0),
              children=[embedded_tree],
            ),
          ],
        ),
      )
      if action is Some(render_action) {
        panel_kids.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 8.0),
              @ui_dsl.border_dyn(fn() {
                ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
              }),
            ]),
            children=[render_action()],
          ),
        )
      }
      let panel_w = if box_w > (260.0 : Float) {
        box_w
      } else {
        (260.0 : Float)
      }
      let pop_box = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=700,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(panel_w),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=8.0,
              blur=22.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.20),
            ),
          ),
        ]),
        test_id="\{base_tid}-panel",
        children=panel_kids,
      )
      @ui_dsl.bind_layout_style(pop_box, fn() {
        let tr = trig_rect.get()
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
          anchor=tr,
          floating_width=panel_w,
          floating_height=264.0,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement=@ui_base.FloatingPlacement::BottomStart,
          offset=4.0,
        )
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
        }
      })
      @ui_dsl.animate_enter(
        pop_box,
        from_opacity=0.0,
        from_sx=0.95,
        from_sy=0.95,
        from_ty=-4.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=160.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      pop_box
    },
  )
  @ui_dsl.column(children=[wrapper, backdrop_layer, popover_layer])
}

///|
// ============================================================================
// Group 3: Status Feedback & Advanced Input
// (alert, spinner, result_view, file_dropzone, color_picker, pin_input)
// ============================================================================

///|
/// Semantic tone for `alert` (`Default` / `Info` / `Success` / `Warning` / `Danger`,
/// matching Naive UI `n-alert type`).
#derive(Eq, Debug)
pub(all) enum AlertVariant {
  Default
  Info
  Success
  Warning
  Danger
}

///|
/// Smooth 120Hz render-thread horizontal marquee (`n-marquee` parity) using GPU
/// `Transform2D::translate` with zero Signal timers.
pub fn marquee(
  text : String,
  speed_px_per_sec~ : Float = 48.0,
  gap~ : Float = 48.0,
  size~ : Float = 13.5,
  test_id? : String,
) -> @ui_dsl.Node {
  let make_copy = fn() -> @ui_dsl.Node {
    let t = @ui_dsl.text(
      text,
      size~,
      color=@ui_dsl.use_theme_peek().text_secondary,
    )
    @ui_dsl.bind_text_style(t, fn() {
      {
        font_size: size,
        weight: @ui_protocol.FontWeight::Regular,
        color: @ui_dsl.use_theme().text_secondary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.pad_edge(@ui_protocol.Edge::only(right=gap)),
      ]),
      children=[t],
    )
  }
  let copy1 = make_copy()
  let copy2 = make_copy()
  let copy1_rect = @ui_dsl.use_node_rect(copy1)
  let track = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    children=[copy1, copy2],
  )
  let offset_x : Ref[Double] = Ref(0.0)
  let timer_on : Ref[Bool] = Ref(false)
  @ui_dsl.on_mounted(fn() {
    if !timer_on.val {
      timer_on.val = true
      @ui_protocol.begin_frame_timer()
    }
  })
  @ui_reactive.on_cleanup(fn() {
    if timer_on.val {
      timer_on.val = false
      @ui_protocol.end_frame_timer()
    }
  })
  @ui_dsl.on_frame_step(fn(dt_ms) {
    if dt_ms <= 0.0 {
      return
    }
    let span = copy1_rect.peek().width.to_double()
    let cycle = if span > 16.0 {
      span
    } else {
      Float::from_int(text.length()).to_double() * 8.0 + gap.to_double()
    }
    let mut next = offset_x.val +
      speed_px_per_sec.to_double() * (dt_ms / 1000.0)
    if cycle > 1.0 && next >= cycle {
      next = next - cycle
    }
    offset_x.val = next
    @ui_protocol.emit_set_transform(
      track.id(),
      @ui_protocol.Transform2D::translate(Float::from_double(-next), 0.0),
    )
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.clip_overflow(),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id?,
    children=[track],
  )
}

///|
/// Crisp anti-aliased Naive UI filled semantic icon for `alert` (no outer translucent circle ring).
fn alert_semantic_icon_rgba(
  variant : AlertVariant,
  size : Int32,
  color : @ui_protocol.Color,
) -> Bytes {
  let s = if size < 16 { 16 } else { size }
  let sd = s.to_double()
  let buf = FixedArray::make(s * s * 4, b'\x00')
  let mut y = 0
  while y < s {
    let v = (y.to_double() + 0.5) / sd
    let mut x = 0
    while x < s {
      let u = (x.to_double() + 0.5) / sd
      let dx = u - 0.5
      let dy = v - 0.5
      let r_dist = (dx * dx + dy * dy).sqrt()
      let mut shape_cov = 0.0
      let mut cutout_cov = 0.0
      match variant {
        Warning => {
          // Rounded equilateral triangle (Naive UI Warning icon)
          let py = (v - 0.16) / 0.68
          let half_w = py * 0.44
          let tri_d = if py < 0.0 {
            (dx * dx + (v - 0.16) * (v - 0.16)).sqrt()
          } else if py > 1.0 {
            let ex = if dx.abs() > 0.44 { dx.abs() - 0.44 } else { 0.0 }
            (ex * ex + (v - 0.84) * (v - 0.84)).sqrt()
          } else {
            dx.abs() - half_w
          }
          shape_cov = fw_clamp_d(0.5 - (tri_d - 0.03) * sd, 0.0, 1.0)
          // Exclamation stem + dot cutout
          let stem = dx.abs() < 0.048 && v >= 0.36 && v <= 0.60
          let dot_d = (dx * dx + (v - 0.71) * (v - 0.71)).sqrt()
          if stem || dot_d < 0.052 {
            cutout_cov = 1.0
          }
        }
        Info | Default => {
          shape_cov = fw_clamp_d(0.5 - (r_dist - 0.44) * sd, 0.0, 1.0)
          let dot_d = (dx * dx + (v - 0.31) * (v - 0.31)).sqrt()
          let stem = dx.abs() < 0.05 && v >= 0.44 && v <= 0.73
          if dot_d < 0.055 || stem {
            cutout_cov = 1.0
          }
        }
        Success => {
          shape_cov = fw_clamp_d(0.5 - (r_dist - 0.44) * sd, 0.0, 1.0)
          // Two-segment checkmark distance
          let d1 = {
            let ax = 0.30
            let ay = 0.51
            let bx = 0.44
            let by = 0.65
            let vx = bx - ax
            let vy = by - ay
            let t = fw_clamp_d(
              ((u - ax) * vx + (v - ay) * vy) / (vx * vx + vy * vy),
              0.0,
              1.0,
            )
            let px = ax + vx * t
            let py = ay + vy * t
            ((u - px) * (u - px) + (v - py) * (v - py)).sqrt()
          }
          let d2 = {
            let ax = 0.44
            let ay = 0.65
            let bx = 0.72
            let by = 0.36
            let vx = bx - ax
            let vy = by - ay
            let t = fw_clamp_d(
              ((u - ax) * vx + (v - ay) * vy) / (vx * vx + vy * vy),
              0.0,
              1.0,
            )
            let px = ax + vx * t
            let py = ay + vy * t
            ((u - px) * (u - px) + (v - py) * (v - py)).sqrt()
          }
          let d_chk = if d1 < d2 { d1 } else { d2 }
          cutout_cov = fw_clamp_d(0.5 - (d_chk - 0.052) * sd, 0.0, 1.0)
        }
        Danger => {
          shape_cov = fw_clamp_d(0.5 - (r_dist - 0.44) * sd, 0.0, 1.0)
          let d1 = {
            let ax = 0.34
            let ay = 0.34
            let bx = 0.66
            let by = 0.66
            let vx = bx - ax
            let vy = by - ay
            let t = fw_clamp_d(
              ((u - ax) * vx + (v - ay) * vy) / (vx * vx + vy * vy),
              0.0,
              1.0,
            )
            let px = ax + vx * t
            let py = ay + vy * t
            ((u - px) * (u - px) + (v - py) * (v - py)).sqrt()
          }
          let d2 = {
            let ax = 0.66
            let ay = 0.34
            let bx = 0.34
            let by = 0.66
            let vx = bx - ax
            let vy = by - ay
            let t = fw_clamp_d(
              ((u - ax) * vx + (v - ay) * vy) / (vx * vx + vy * vy),
              0.0,
              1.0,
            )
            let px = ax + vx * t
            let py = ay + vy * t
            ((u - px) * (u - px) + (v - py) * (v - py)).sqrt()
          }
          let d_x = if d1 < d2 { d1 } else { d2 }
          cutout_cov = fw_clamp_d(0.5 - (d_x - 0.052) * sd, 0.0, 1.0)
        }
      }
      let final_cov = shape_cov * (1.0 - cutout_cov)
      if final_cov > 0.004 {
        let a_i = fw_clamp_d(
          color.a.to_int().to_double() * final_cov + 0.5,
          0.0,
          255.0,
        ).to_int()
        let off = (y * s + x) * 4
        buf[off] = color.r
        buf[off + 1] = color.g
        buf[off + 2] = color.b
        buf[off + 3] = a_i.to_byte()
      }
      x = x + 1
    }
    y = y + 1
  }
  Bytes::from_array(buf)
}

///|
/// Naive UI-aligned inline alert banner (`Default` / `Info` / `Success` / `Warning` / `Danger`)
/// with direct filled semantic icon (no outer circle badge), optional `bordered=false`,
/// `show_icon=false`, custom `icon` / `content` slots, optional `marquee=true` scrolling banner,
/// and smooth 120Hz `fade-in-height-expand` close collapse animation that smoothly contracts
/// the parent container height alongside the disappearing banner.
pub fn alert(
  title : String,
  description~ : String = "",
  variant~ : AlertVariant = AlertVariant::Info,
  bordered~ : Bool = true,
  show_icon~ : Bool = true,
  closable~ : Bool = false,
  marquee_scroll~ : Bool = false,
  icon? : () -> @ui_dsl.Node,
  content? : () -> @ui_dsl.Node,
  visible? : @ui_reactive.Signal[Bool],
  on_close? : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let is_visible = match visible {
    Some(sig) => sig
    None => @ui_reactive.use_signal(true)
  }
  let tone_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Default => t.text_secondary
      Info => t.info
      Success => t.success
      Warning => t.warning
      Danger => t.danger
    }
  }
  let surface_bg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Default => t.bg_surface_secondary
      _ => color_with_alpha(tone_color(t), b'\x1A')
    }
  }
  let surface_border = fn(
    t : @ui_dsl.ThemeTokens,
  ) -> (@ui_protocol.Color, Float) {
    if !bordered {
      return (@ui_protocol.Color::rgba(0, 0, 0, 0.0), (0.0 : Float))
    }
    match variant {
      Default => (t.border, (1.0 : Float))
      _ => (color_with_alpha(tone_color(t), b'\x4D'), (1.0 : Float))
    }
  }
  let active_wrapper_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    if !is_visible.get() {
      if active_wrapper_id.val is Some(wid) {
        active_wrapper_id.val = None
        let tr = motion_height_expand()
        @ui_protocol.emit_set_transition(wid, 0xFFFFU, tr)
        @ui_protocol.emit_set_layout(wid, {
          ..@ui_protocol.LayoutStyle::empty(),
          height: Some(@ui_protocol.Size::Px(0.0)),
          max_height: Some(@ui_protocol.Size::Px(0.0)),
          min_height: Some(@ui_protocol.Size::Px(0.0)),
        })
        @ui_protocol.emit_set_visual(wid, {
          ..@ui_protocol.VisualStyle::empty(),
          clip_overflow: Some(true),
          opacity: Some((0.0 : Float)),
          pointer_events_none: Some(true),
        })
      }
    }
  })
  let close_tid = match test_id {
    Some(tid) => "\{tid}-close"
    None => "alert-close"
  }
  @ui_dsl.show(
    fn() { is_visible.get() },
    exit_transition=motion_height_expand(),
    exit_opacity=0.0,
    exit_sx=0.98,
    exit_sy=0.98,
    fn() {
      let t0 = @ui_dsl.use_theme_peek()
      let body : Array[@ui_dsl.Node] = []
      if !title.is_empty() {
        let title_node = @ui_dsl.text(
          title,
          size=15.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=t0.text_primary,
        )
        @ui_dsl.bind_text_style(title_node, fn() {
          {
            font_size: 15.0,
            weight: @ui_protocol.FontWeight::Medium,
            color: @ui_dsl.use_theme().text_primary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        body.push(title_node)
      }
      match content {
        Some(render_body) => body.push(render_body())
        None =>
          if !description.is_empty() {
            if marquee_scroll {
              body.push(marquee(description, size=13.5))
            } else {
              let desc_node = @ui_dsl.text(
                description,
                size=13.5,
                color=t0.text_secondary,
              )
              @ui_dsl.bind_text_style(desc_node, fn() {
                {
                  font_size: 13.5,
                  weight: @ui_protocol.FontWeight::Regular,
                  color: @ui_dsl.use_theme().text_secondary,
                  align: @ui_protocol.TextAlign::Left,
                  monospace: false,
                }
              })
              body.push(desc_node)
            }
          }
      }
      let row_children : Array[@ui_dsl.Node] = []
      if show_icon {
        let icon_node : @ui_dsl.Node = match icon {
          Some(custom_icon) =>
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(20.0),
                @ui_dsl.h(20.0),
                @ui_dsl.flex_shrink(0.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=1.0)),
              ]),
              children=[custom_icon()],
            )
          None => {
            let icon_px = 40
            let init_rgba = alert_semantic_icon_rgba(
              variant,
              icon_px,
              tone_color(t0),
            )
            let img = @ui_dsl.image_rgba(
              init_rgba,
              img_width=icon_px,
              img_height=icon_px,
              width=@ui_protocol.Size::Px(20.0),
              height=@ui_protocol.Size::Px(20.0),
            )
            let _ = @ui_reactive.use_effect(fn() {
              let col = tone_color(@ui_dsl.use_theme())
              let rgba = alert_semantic_icon_rgba(variant, icon_px, col)
              let img_id = @ui_protocol.hash_rgba_image(icon_px, icon_px, rgba)
              @ui_protocol.emit_set_image(
                img.id(),
                img_id,
                icon_px,
                icon_px,
                rgba,
              )
            })
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(20.0),
                @ui_dsl.h(20.0),
                @ui_dsl.flex_shrink(0.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
              ]),
              children=[img],
            )
          }
        }
        row_children.push(icon_node)
      }
      row_children.push(
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
            @ui_dsl.gap(5.0),
          ]),
          children=body,
        ),
      )
      if closable {
        let close_hov = @ui_reactive.use_signal(false)
        let close_glyph = @ui_dsl.text(
          "×",
          size=16.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=t0.text_muted,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(close_glyph, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 16.0,
            weight: @ui_protocol.FontWeight::Medium,
            color: if close_hov.get() {
              t.text_primary
            } else {
              t.text_muted
            },
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        let close_box = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(22.0),
            @ui_dsl.h(22.0),
            @ui_dsl.flex_shrink(0.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.bg_dyn(fn() {
              if close_hov.get() {
                color_with_alpha(@ui_dsl.use_theme().text_primary, b'\x1A')
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              }
            }),
            @ui_dsl.animate(motion_color_transition()),
          ]),
          test_id=close_tid,
          children=[close_glyph],
        )
        let hov_hid = @ui_protocol.register_handler(fn(ev) {
          match ev {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => close_hov.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => close_hov.set(false)
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          close_box.id(),
          @ui_protocol.EventKind::PointerEnter,
          hov_hid,
        )
        @ui_protocol.emit_bind_event(
          close_box.id(),
          @ui_protocol.EventKind::PointerLeave,
          hov_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(hov_hid)
        })
        let close_btn = @ui_base.headless_button(close_box, "Close alert", on_press=fn() {
          is_visible.set(false)
          if on_close is Some(cb) {
            cb()
          }
        })
        row_children.push(close_btn)
      }
      let banner = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(16.0, 13.0),
          @ui_dsl.gap(12.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.align(
            if description.is_empty() && content is None {
              @ui_protocol.Align::Center
            } else {
              @ui_protocol.Align::Start
            },
          ),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() { surface_bg(@ui_dsl.use_theme()) }),
          @ui_dsl.border_dyn(fn() {
            let (bc, bw) = surface_border(@ui_dsl.use_theme())
            (bw, bc)
          }),
        ]),
        test_id?,
        children=row_children,
      )
      let collapse_wrap = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.clip_overflow(),
          @ui_dsl.animate(motion_height_expand()),
        ]),
        children=[banner],
      )
      active_wrapper_id.val = Some(collapse_wrap.id())
      @ui_dsl.animate_enter(
        collapse_wrap,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=motion_fade_down(),
      )
      @ui_dsl.with_semantics(
        collapse_wrap,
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
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  icon_node? : () -> @ui_dsl.Node,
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
      Info => t.info
      Forbidden => t.danger
      NotFound => t.text_muted
    }
  }
  let (emblem_sz, title_sz, pad_px) : (Float, Float, Float) = match size {
    Tiny => (40.0, 15.0, 16.0)
    Small => (48.0, 16.5, 22.0)
    Medium => (58.0, 18.0, 32.0)
    Large => (70.0, 21.0, 40.0)
  }
  let emblem = match icon_node {
    Some(render_ic) => render_ic()
    None => {
      let glyph_sz = if glyph.length() > 1 {
        (16.0 : Float)
      } else {
        emblem_sz * (0.42 : Float)
      }
      let glyph_txt = @ui_dsl.text(
        glyph,
        size=glyph_sz,
        weight=@ui_protocol.FontWeight::Bold,
        color=tone(@ui_dsl.use_theme_peek()),
      )
      @ui_dsl.bind_text_style(glyph_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: glyph_sz,
          weight: @ui_protocol.FontWeight::Bold,
          color: tone(t),
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(emblem_sz),
          @ui_dsl.h(emblem_sz),
          @ui_dsl.radius(emblem_sz * (0.5 : Float)),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.animate(motion_spring_pop()),
          @ui_dsl.bg_dyn(fn() {
            color_with_alpha(tone(@ui_dsl.use_theme()), b'\x22')
          }),
          @ui_dsl.border_dyn(fn() { ((2.0 : Float), tone(@ui_dsl.use_theme())) }),
        ]),
        children=[glyph_txt],
      )
    }
  }
  @ui_dsl.animate_enter(
    emblem,
    from_opacity=0.0,
    from_ty=-8.0,
    transition=motion_spring_pop(),
  )
  let title_txt = @ui_dsl.text(
    title,
    size=title_sz,
    weight=@ui_protocol.FontWeight::Bold,
    color=@ui_dsl.use_theme_peek().text_primary,
  )
  @ui_dsl.bind_text_style(title_txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: title_sz,
      weight: @ui_protocol.FontWeight::Bold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let children : Array[@ui_dsl.Node] = [emblem, title_txt]
  if !subtitle.is_empty() {
    let sub_txt = @ui_dsl.text(
      subtitle,
      size=13.5,
      color=@ui_dsl.use_theme_peek().text_secondary,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(sub_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 13.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    children.push(sub_txt)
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
      @ui_dsl.pad(pad_px),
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
  @ui_dsl.use_theme_peek().focus_ring_shadow(active, color=c)
}

///|
/// Segmented OTP / verification PIN input (`N` cells bound to `Signal[String]`) with
/// Naive UI `n-input-otp` parity: `length`, `mask`, `size`, `status`, `block` full-width layout,
/// `gap`, custom `separator` slot, `allow_input` pattern filter, `placeholder`, `read_only`,
/// `clearable`, `disabled`, active-cell focus glow, keyboard navigation, and multi-char paste.
pub fn pin_input(
  value : @ui_reactive.Signal[String],
  length~ : Int32 = 6,
  mask~ : Bool = false,
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  block~ : Bool = false,
  gap~ : Float = 8.0,
  placeholder~ : String = "",
  read_only~ : Bool = false,
  allow_input? : (Char) -> Bool,
  separator? : (Int32) -> @ui_dsl.Node?,
  clearable~ : Bool = false,
  disabled~ : Bool = false,
  on_change? : (String) -> Unit,
  on_complete? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let (eff_size, eff_status, disabled) = resolve_form_control(
    size, status, disabled,
  )
  let (cell_w, cell_h, cell_fs) : (Float, Float, Float) = match eff_size {
    Tiny => (28.0, 30.0, 13.0)
    Small => (32.0, 36.0, 14.5)
    Medium => (38.0, 42.0, 16.0)
    Large => (44.0, 48.0, 18.0)
  }
  let char_allowed = fn(c : Char) -> Bool {
    match allow_input {
      Some(pred) => pred(c)
      None => is_pin_char(c)
    }
  }
  let parse_to_slots = fn(raw : String, n : Int32) -> Array[String] {
    let arr : Array[String] = Array::make(n, "")
    let mut pos = 0
    for c in raw {
      if pos >= n {
        break
      }
      if char_allowed(c) {
        let sb = StringBuilder()
        sb.write_char(c)
        arr[pos] = sb.to_string()
        pos += 1
      }
    }
    arr
  }
  let n = if length < 1 { 1 } else { length }
  let slots = @ui_reactive.use_signal(parse_to_slots(value.peek(), n))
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
      let next_slots = parse_to_slots(next_val, n)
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
    if disabled || read_only {
      return
    }
    let valid_chars : Array[Char] = []
    for c in raw {
      if char_allowed(c) {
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
      if !read_only {
        apply_text_at_active(@ui_protocol.clipboard_get_text())
      }
      return
    }
    let pos = active_slot.peek()
    if key_code == @ui_protocol.KEY_BACKSPACE {
      if read_only {
        return
      }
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
      if read_only {
        return
      }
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
    let cell_txt = @ui_dsl.text_dyn(
      fn() {
        let cur = slots.get()
        let ch = if idx < cur.length() { cur[idx] } else { "" }
        if ch.is_empty() {
          placeholder
        } else if mask {
          "•"
        } else {
          ch
        }
      },
      size=cell_fs,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=@ui_dsl.use_theme_peek().text_primary,
    )
    @ui_dsl.bind_text_style(cell_txt, fn() {
      let t = @ui_dsl.use_theme()
      let cur = slots.get()
      let is_empty = !(idx < cur.length() && !cur[idx].is_empty())
      {
        font_size: cell_fs,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: if is_empty {
          t.text_muted
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let cell_props : Array[@ui_dsl.StyleProp] = [
      if block {
        @ui_dsl.flex_grow(1.0)
      } else {
        @ui_dsl.w(cell_w)
      },
      @ui_dsl.min_width(@ui_protocol.Size::Px(cell_w)),
      @ui_dsl.h(cell_h),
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
          radius: Some((8.0 : Float)),
          border_width: Some(
            if is_active {
              (1.5 : Float)
            } else {
              (1.0 : Float)
            },
          ),
          border_color: Some(bc),
          shadow: Some(pin_focus_glow(ring_c, is_active)),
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
    ]
    let cell = @ui_dsl.row(
      style=@ui_dsl.Style::of(cell_props),
      test_id=cell_tid,
      children=[cell_txt],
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
    if idx + 1 < n {
      if separator is Some(render_sep) {
        if render_sep(idx) is Some(sep_node) {
          cells.push(sep_node)
        }
      }
    }
  }
  if clearable && !disabled && !read_only {
    let clr_tid = match test_id {
      Some(p) => Some("\{p}-clear")
      None => Some("pin-clear")
    }
    cells.push(
      @ui_dsl.show(fn() { pin_slots_filled_count(slots.get()) > 0 }, fn() {
        let clr_txt = @ui_dsl.text(
          "×",
          size=13.0,
          color=@ui_dsl.use_theme_peek().text_muted,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(clr_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 13.0,
            weight: @ui_protocol.FontWeight::Medium,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        let clr_box = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(22.0),
            @ui_dsl.h(22.0),
            @ui_dsl.radius(999.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          test_id?=clr_tid,
          children=[clr_txt],
        )
        @ui_base.headless_button(clr_box, "Clear PIN", on_press=fn() {
          let empty_slots : Array[String] = Array::make(n, "")
          focus_slot(0)
          commit_slots(empty_slots, false)
        })
      }),
    )
  }
  let container_props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.gap(gap),
    @ui_dsl.align(@ui_protocol.Align::Center),
  ]
  if block {
    container_props.push(@ui_dsl.w_fill())
  }
  let container = @ui_dsl.row(
    style=@ui_dsl.Style::of(container_props),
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
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  block~ : Bool = false,
  gap~ : Float = 8.0,
  placeholder~ : String = "",
  read_only~ : Bool = false,
  allow_input? : (Char) -> Bool,
  separator? : (Int32) -> @ui_dsl.Node?,
  clearable~ : Bool = false,
  disabled~ : Bool = false,
  on_change? : (String) -> Unit,
  on_complete? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  pin_input(
    value,
    length~,
    mask~,
    size?,
    status?,
    block~,
    gap~,
    placeholder~,
    read_only~,
    allow_input?,
    separator?,
    clearable~,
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
  lazy_mount~ : Bool = false,
  on_change? : (Array[String]) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let exp_sig = match expanded {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let headless_items : Array[@ui_base.HeadlessCollapseItem] = Array(
    capacity=items.length(),
  )
  for item in items {
    headless_items.push({
      id: item.id,
      label: item.title,
      disabled: item.disabled,
    })
  }
  let chev_tr = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  @ui_base.headless_collapse(
    headless_items,
    expanded=exp_sig,
    accordion~,
    on_change?,
    render_item=fn(i, _hitem, is_open, hovered, _do_toggle) {
      let item = items[i]
      let pid = item.id
      let is_disabled = item.disabled
      let t0 = @ui_dsl.use_theme_peek()
      let item_children : Array[@ui_dsl.Node] = []
      if i > 0 {
        item_children.push(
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
          @ui_dsl.opacity(
            if is_disabled {
              (0.5 : Float)
            } else {
              (1.0 : Float)
            },
          ),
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
      let body_node = if lazy_mount {
        @ui_dsl.show(
          is_open,
          exit_transition=body_tr,
          exit_opacity=0.0,
          exit_ty=-4.0,
          fn() {
            let p = @ui_dsl.column(
              style=@ui_dsl.Style::of(content_props),
              test_id?=body_tid,
              children=[(item.content)()],
            )
            @ui_dsl.animate_enter(
              p,
              from_opacity=0.0,
              from_ty=-4.0,
              transition=body_tr,
            )
            p
          },
        )
      } else {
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
        body_clip
      }
      item_children.push(header)
      item_children.push(body_node)
      (
        header,
        @ui_dsl.column(width=@ui_protocol.Size::Fill, children=item_children),
      )
    },
    render_group=fn(panels) {
      let root_props : Array[@ui_dsl.StyleProp] = [@ui_dsl.w_fill()]
      if bordered {
        root_props.push(@ui_dsl.clip_overflow())
        root_props.push(
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
        )
        root_props.push(@ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }))
        root_props.push(
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border)
          }),
        )
      }
      @ui_dsl.column(
        style=@ui_dsl.Style::of(root_props),
        test_id?,
        children=panels,
      )
    },
  )
}

///|
/// Non-interactive tiled watermark overlay (`pointer_events_none`) rendered cleanly over `children`.
/// Supports GPU `rotate` angle (radians, default `-0.35`), `fullscreen` fixed viewport coverage,
/// and optional multiline `lines`.
pub fn watermark(
  content : String,
  children : Array[@ui_dsl.Node],
  lines~ : Array[String] = [],
  font_size~ : Float = 14.0,
  opacity~ : Float = 0.10,
  rotate~ : Float = -0.35,
  fullscreen~ : Bool = false,
  rows~ : Int32 = 4,
  columns~ : Int32 = 3,
  gap_x~ : Float = 72.0,
  gap_y~ : Float = 56.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let min_rows = if rows < 1 { 1 } else if rows > 20 { 20 } else { rows }
  let min_cols = if columns < 1 {
    1
  } else if columns > 20 {
    20
  } else {
    columns
  }
  let text_lines = if lines.is_empty() { [content] } else { lines }
  let mut max_chars = 6
  for line in text_lines {
    if line.length() > max_chars {
      max_chars = line.length()
    }
  }
  let est_cell_w = Float::from_int(max_chars) * font_size * (0.62 : Float) +
    gap_x
  let est_cell_h = Float::from_int(text_lines.length()) *
    font_size *
    (1.4 : Float) +
    gap_y
  let overlay_tid = test_id.map(fn(p) { "\{p}-overlay" })
  let wm_overlay = @ui_dsl.overlay(
    position=if fullscreen {
      @ui_protocol.PositionMode::Fixed
    } else {
      @ui_protocol.PositionMode::Absolute
    },
    top=0.0,
    right=0.0,
    bottom=0.0,
    left=0.0,
    z_index=if fullscreen { 900 } else { 10 },
    style=@ui_dsl.Style::of([
      @ui_dsl.pointer_events_none(),
      @ui_dsl.opacity(opacity),
      @ui_dsl.gap(gap_y),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceAround),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.clip_overflow(),
    ]),
    test_id?=overlay_tid,
    children=[],
  )
  let all_children = children.copy()
  all_children.push(wm_overlay)
  let host = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.clip_overflow(),
      @ui_dsl.w_fill(),
    ]),
    test_id?,
    children=all_children,
  )
  let host_rect = @ui_dsl.use_node_rect(host)
  let grid_dims = @ui_reactive.use_memo(fn() -> (Int32, Int32) {
    let r = host_rect.get()
    if r.width <= (1.0 : Float) || r.height <= (1.0 : Float) {
      (min_rows, min_cols)
    } else {
      let calc_cols = (r.width / est_cell_w).to_int() + 1
      let calc_rows = (r.height / est_cell_h).to_int() + 1
      let eff_c = if calc_cols < min_cols {
        min_cols
      } else if calc_cols > 14 {
        14
      } else {
        calc_cols
      }
      let eff_r = if calc_rows < min_rows {
        min_rows
      } else if calc_rows > 16 {
        16
      } else {
        calc_rows
      }
      (eff_r, eff_c)
    }
  })
  let tiles = @ui_dsl.for_each(
    fn() {
      let (rc, cc) = grid_dims.get()
      let out : Array[(Int32, Int32)] = []
      for r in 0..<rc {
        out.push((r, cc))
      }
      out
    },
    key=fn(pair) { "\{pair.0}:\{pair.1}" },
    gap=gap_y,
    width=@ui_protocol.Size::Fill,
    fn(pair) {
      let (r, col_count) = pair
      let row_cells : Array[@ui_dsl.Node] = []
      for _ in 0..<col_count {
        let cell_lines : Array[@ui_dsl.Node] = []
        for line in text_lines {
          let mark = @ui_dsl.text(
            line,
            size=font_size,
            weight=@ui_protocol.FontWeight::Medium,
            color=@ui_dsl.use_theme_peek().text_muted,
            align=@ui_protocol.TextAlign::Center,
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
          cell_lines.push(mark)
        }
        let cell_node = @ui_dsl.column(
          gap=2.0,
          align=@ui_protocol.Align::Center,
          children=cell_lines,
        )
        if rotate != (0.0 : Float) {
          @ui_protocol.emit_set_transform(cell_node.id(), {
            tx: (0.0 : Float),
            ty: (0.0 : Float),
            sx: (1.0 : Float),
            sy: (1.0 : Float),
            rotation: rotate,
          })
        }
        row_cells.push(cell_node)
      }
      let stagger_left : Float = if r % 2 == 1 { gap_x * 0.5 } else { 0.0 }
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(gap_x),
          @ui_dsl.pad_edge(@ui_protocol.Edge::only(left=stagger_left)),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceAround),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.clip_overflow(),
          @ui_dsl.pointer_events_none(),
        ]),
        children=row_cells,
      )
    },
  )
  @ui_protocol.emit_set_visual(tiles.id(), {
    ..@ui_protocol.VisualStyle::empty(),
    clip_overflow: Some(true),
    pointer_events_none: Some(true),
  })
  @ui_protocol.emit_insert_child(wm_overlay.id(), tiles.id(), index=-1)
  host
}
