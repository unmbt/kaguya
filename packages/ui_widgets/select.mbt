///|
/// Production Select & Multi-Select widgets (`select`, `multi_select`) designed
/// in strict parity with Naive UI `NSelect` (`D:\project\npm\naive-ui\src\select\`).
///
/// Supports:
/// - Single & multiple selection with 4 `ControlSize` tiers (`Tiny`/`Small`/`Medium`/`Large`)
///   and independent `menu_size`, plus `InputStatus` (`Default`/`Warning`/`Error`).
/// - Flat options, option groups (`SelectOptionEntry::Group`), and custom field mapping
///   (`SelectRawNode` + `select_entries_from_raw`).
/// - High-performance virtual scrolling (`virtual_scroll=true`) via `virtual_list_dynamic`
///   for 42,000+ options in O(viewport) nodes.
/// - `consistent_menu_width` (`true` matches trigger width; `false` auto-expands to fit).
/// - `filterable` (default substring + custom `filter`), `remote` async search with
///   `loading` / `loading_signal` and remote option memorization, `clear_filter_after_select`.
/// - Dynamic option creation (`tag=true`, `on_create`, `clear_created_options_on_clear`)
///   and inline Tag Input mode (`show_menu=false`, `show_arrow=false`).
/// - `fallback_option` (`Default` / `Disabled` / `Custom`), `max_tag_count_mode`
///   (`Unlimited` / `Fixed(n)` / `Responsive` single-line with hover overflow popover).
/// - Custom renderers & slots: `render_label`, `render_group_label`, `render_option`,
///   `render_option_wrapper`, `render_tag`, `render_arrow`, `header`, `action`, `empty`.
/// - Full callbacks (`on_change`, `on_update_value`/`on_update_values`, `on_search`,
///   `on_clear`, `on_focus`, `on_blur`, `on_update_show`, `on_scroll`) and imperative
///   `SelectController` (`focus`, `blur`, `focus_input`, `blur_input`, `open`, `close`).
///
/// 100% pure MoonBit dual-target (`--target all`), Run-Once compliant, zero C FFI.

///|
/// Structured option item for `select` and `multi_select`.
#derive(Eq, Debug)
pub(all) struct SelectOption {
  value : String
  label : String
  disabled : Bool
  tag : String
  description : String
  color : @ui_protocol.Color?
}

///|
/// Construct a `SelectOption`.
pub fn SelectOption::new(
  value : String,
  label : String,
  disabled~ : Bool = false,
  tag~ : String = "",
  description~ : String = "",
  color? : @ui_protocol.Color,
) -> SelectOption {
  { value, label, disabled, tag, description, color, }
}

///|
/// Construct a `SelectOption` from a `(value, label)` tuple.
pub fn SelectOption::from_pair(pair : (String, String)) -> SelectOption {
  {
    value: pair.0,
    label: pair.1,
    disabled: false,
    tag: "",
    description: "",
    color: None,
  }
}

///|
/// Mixed option entry (leaf option or grouped option list), matching Naive UI
/// `SelectOption | SelectGroupOption`.
#derive(Eq, Debug)
pub(all) enum SelectOptionEntry {
  Option(SelectOption)
  Group(key~ : String, label~ : String, children~ : Array[SelectOption])
}

///|
/// Construct a single leaf `SelectOptionEntry`.
pub fn SelectOptionEntry::item(opt : SelectOption) -> SelectOptionEntry {
  SelectOptionEntry::Option(opt)
}

///|
/// Construct a grouped `SelectOptionEntry`.
pub fn SelectOptionEntry::group(
  key~ : String,
  label~ : String,
  children~ : Array[SelectOption],
) -> SelectOptionEntry {
  SelectOptionEntry::Group(key~, label~, children~)
}

///|
/// Raw record node for custom-field mapping (`label_field` / `value_field` /
/// `children_field`), matching Naive UI's `custom-field` API.
#derive(Eq, Debug)
pub(all) struct SelectRawNode {
  fields : Map[String, String]
  disabled : Bool
  is_group : Bool
  key : String
  children_map : Map[String, Array[SelectRawNode]]
}

///|
/// Construct a leaf `SelectRawNode` with arbitrary key/value string fields.
pub fn SelectRawNode::option(
  fields : Map[String, String],
  disabled~ : Bool = false,
) -> SelectRawNode {
  { fields, disabled, is_group: false, key: "", children_map: Map([]), }
}

///|
/// Construct a group `SelectRawNode` whose child array is stored under `children_field`.
pub fn SelectRawNode::group(
  key~ : String,
  fields : Map[String, String],
  children_field~ : String = "children",
  children~ : Array[SelectRawNode] = [],
) -> SelectRawNode {
  let cmap : Map[String, Array[SelectRawNode]] = Map([])
  cmap[children_field] = children
  { fields, disabled: false, is_group: true, key, children_map: cmap, }
}

///|
/// Convert an array of `SelectRawNode` records into `Array[SelectOptionEntry]`
/// using custom `label_field`, `value_field`, and `children_field` keys.
pub fn select_entries_from_raw(
  raw : Array[SelectRawNode],
  label_field~ : String = "label",
  value_field~ : String = "value",
  children_field~ : String = "children",
) -> Array[SelectOptionEntry] {
  let out : Array[SelectOptionEntry] = Array(capacity=raw.length())
  for node in raw {
    if node.is_group {
      let grp_label = match node.fields.get(label_field) {
        Some(l) => l
        None => node.key
      }
      let raw_children = match node.children_map.get(children_field) {
        Some(arr) => arr
        None => []
      }
      let children : Array[SelectOption] = Array(capacity=raw_children.length())
      for ch in raw_children {
        let v = match ch.fields.get(value_field) {
          Some(s) => s
          None => ""
        }
        let l = match ch.fields.get(label_field) {
          Some(s) => s
          None => v
        }
        children.push(SelectOption::new(v, l, disabled=ch.disabled))
      }
      out.push(
        SelectOptionEntry::Group(
          key=if node.key.is_empty() { grp_label } else { node.key },
          label=grp_label,
          children~,
        ),
      )
    } else {
      let v = match node.fields.get(value_field) {
        Some(s) => s
        None => ""
      }
      let l = match node.fields.get(label_field) {
        Some(s) => s
        None => v
      }
      out.push(
        SelectOptionEntry::Option(
          SelectOption::new(v, l, disabled=node.disabled),
        ),
      )
    }
  }
  out
}

///|
/// Tag count collapse strategy for `multi_select` (`max-tag-count`).
#derive(Eq, Debug)
pub(all) enum SelectMaxTagCount {
  Unlimited
  Fixed(Int32)
  Responsive
}

///|
/// Fallback resolution behavior when a controlled value is absent from `options`.
pub(all) enum SelectFallbackMode {
  Default
  Disabled
  Custom((String) -> SelectOption)
}

///|
/// Scroll event payload delivered by `select` / `multi_select` `on_scroll`.
#derive(Eq, Debug)
pub(all) struct SelectScrollInfo {
  scroll_y : Float
  viewport_height : Float
  content_height : Float
  at_bottom : Bool
}

///|
/// Imperative handle for `select` / `multi_select` matching Naive UI `SelectInst`.
pub struct SelectController {
  focus_fn : Ref[() -> Unit]
  blur_fn : Ref[() -> Unit]
  focus_input_fn : Ref[() -> Unit]
  blur_input_fn : Ref[() -> Unit]
  open_fn : Ref[() -> Unit]
  close_fn : Ref[() -> Unit]
}

///|
/// Create an unbound `SelectController` handle to pass into `select(..., controller=...)`
/// or `multi_select(..., controller=...)`.
pub fn SelectController::new() -> SelectController {
  {
    focus_fn: Ref(fn() {  }),
    blur_fn: Ref(fn() {  }),
    focus_input_fn: Ref(fn() {  }),
    blur_input_fn: Ref(fn() {  }),
    open_fn: Ref(fn() {  }),
    close_fn: Ref(fn() {  }),
  }
}

///|
/// Programmatically focus the Select trigger (and open menu if `show_on_focus=true`).
pub fn SelectController::focus(self : SelectController) -> Unit {
  (self.focus_fn.val)()
}

///|
/// Programmatically blur the Select trigger and close its menu.
pub fn SelectController::blur(self : SelectController) -> Unit {
  (self.blur_fn.val)()
}

///|
/// Programmatically focus the Select's filter input when `filterable=true`.
pub fn SelectController::focus_input(self : SelectController) -> Unit {
  (self.focus_input_fn.val)()
}

///|
/// Programmatically blur the Select's filter input.
pub fn SelectController::blur_input(self : SelectController) -> Unit {
  (self.blur_input_fn.val)()
}

///|
/// Programmatically open the Select dropdown menu.
pub fn SelectController::open(self : SelectController) -> Unit {
  (self.open_fn.val)()
}

///|
/// Programmatically close the Select dropdown menu.
pub fn SelectController::close(self : SelectController) -> Unit {
  (self.close_fn.val)()
}

///|
#derive(Eq)
priv enum SelectMenuRow {
  GroupHeader(key~ : String, label~ : String)
  Item(opt~ : SelectOption, flat_idx~ : Int32, is_creating~ : Bool)
}

///|
fn select_control_size_to_input_size(size : @ui_dsl.ControlSize) -> InputSize {
  match size {
    Tiny => InputSize::Tiny
    Small => InputSize::Small
    Medium => InputSize::Medium
    Large => InputSize::Large
  }
}

///|
fn select_menu_row_metrics(
  size : @ui_dsl.ControlSize,
) -> (Float, Float, Float, Float) {
  // (row_height, font_size, pad_x, pad_y)
  match size {
    Tiny => (26.0, 12.0, 8.0, 4.0)
    Small => (30.0, 12.5, 10.0, 5.0)
    Medium => (34.0, 13.5, 12.0, 6.5)
    Large => (38.0, 15.0, 14.0, 8.0)
  }
}

///|
fn select_default_match(pattern : String, opt : SelectOption) -> Bool {
  let q = fw_to_lower_ascii(pattern.trim().to_owned())
  if q.is_empty() {
    return true
  }
  fw_to_lower_ascii(opt.label).contains(q) ||
  fw_to_lower_ascii(opt.value).contains(q)
}

///|
fn select_build_base_entries(
  options : Array[(String, String)],
  groups : Array[(String, Array[(String, String)])],
  disabled_values : Array[String],
) -> Array[SelectOptionEntry] {
  let out : Array[SelectOptionEntry] = []
  for opt in options {
    out.push(
      SelectOptionEntry::Option(
        SelectOption::new(
          opt.0,
          opt.1,
          disabled=disabled_values.contains(opt.0),
        ),
      ),
    )
  }
  for grp in groups {
    let ch : Array[SelectOption] = Array(capacity=grp.1.length())
    for opt in grp.1 {
      ch.push(
        SelectOption::new(
          opt.0,
          opt.1,
          disabled=disabled_values.contains(opt.0),
        ),
      )
    }
    out.push(SelectOptionEntry::Group(key=grp.0, label=grp.0, children=ch))
  }
  out
}

///|
fn select_collect_val_map(
  entries : Array[SelectOptionEntry],
  created : Array[SelectOption],
  disabled_values : Array[String],
) -> Map[String, SelectOption] {
  let m : Map[String, SelectOption] = Map([])
  for opt in created {
    let dis = opt.disabled || disabled_values.contains(opt.value)
    m[opt.value] = { ..opt, disabled: dis, }
  }
  for entry in entries {
    match entry {
      SelectOptionEntry::Option(opt) => {
        let dis = opt.disabled || disabled_values.contains(opt.value)
        m[opt.value] = { ..opt, disabled: dis, }
      }
      SelectOptionEntry::Group(children~, ..) =>
        for opt in children {
          let dis = opt.disabled || disabled_values.contains(opt.value)
          m[opt.value] = { ..opt, disabled: dis, }
        }
    }
  }
  m
}

///|
fn select_has_value_or_label(
  entries : Array[SelectOptionEntry],
  created : Array[SelectOption],
  val : String,
  lbl : String,
) -> Bool {
  for opt in created {
    if opt.value == val || opt.label == lbl {
      return true
    }
  }
  for entry in entries {
    match entry {
      SelectOptionEntry::Option(opt) =>
        if opt.value == val || opt.label == lbl {
          return true
        }
      SelectOptionEntry::Group(children~, ..) =>
        for opt in children {
          if opt.value == val || opt.label == lbl {
            return true
          }
        }
    }
  }
  false
}

///|
fn select_build_menu_rows(
  entries : Array[SelectOptionEntry],
  created : Array[SelectOption],
  being_created : SelectOption?,
  disabled_values : Array[String],
  remote : Bool,
  filterable : Bool,
  query : String,
  filter : ((String, SelectOption) -> Bool)?,
) -> (Array[SelectMenuRow], Array[SelectOption]) {
  let rows : Array[SelectMenuRow] = []
  let flat_opts : Array[SelectOption] = []
  let apply_filter = !remote && filterable && !query.trim().is_empty()
  let matches = fn(opt : SelectOption) -> Bool {
    if !apply_filter {
      return true
    }
    match filter {
      Some(f) => f(query, opt)
      None => select_default_match(query, opt)
    }
  }
  if !remote {
    if being_created is Some(bc) {
      if matches(bc) {
        let idx = flat_opts.length()
        flat_opts.push(bc)
        rows.push(SelectMenuRow::Item(opt=bc, flat_idx=idx, is_creating=true))
      }
    }
    for copt in created {
      let opt = {
        ..copt,
        disabled: copt.disabled || disabled_values.contains(copt.value),
      }
      if matches(opt) {
        let idx = flat_opts.length()
        flat_opts.push(opt)
        rows.push(SelectMenuRow::Item(opt~, flat_idx=idx, is_creating=false))
      }
    }
  }
  for entry in entries {
    match entry {
      SelectOptionEntry::Option(raw_opt) => {
        let opt = {
          ..raw_opt,
          disabled: raw_opt.disabled || disabled_values.contains(raw_opt.value),
        }
        if matches(opt) {
          let idx = flat_opts.length()
          flat_opts.push(opt)
          rows.push(SelectMenuRow::Item(opt~, flat_idx=idx, is_creating=false))
        }
      }
      SelectOptionEntry::Group(key~, label~, children~) => {
        let matched : Array[SelectOption] = []
        for raw_opt in children {
          let opt = {
            ..raw_opt,
            disabled: raw_opt.disabled ||
            disabled_values.contains(raw_opt.value),
          }
          if matches(opt) {
            matched.push(opt)
          }
        }
        if !matched.is_empty() {
          rows.push(SelectMenuRow::GroupHeader(key~, label~))
          for opt in matched {
            let idx = flat_opts.length()
            flat_opts.push(opt)
            rows.push(
              SelectMenuRow::Item(opt~, flat_idx=idx, is_creating=false),
            )
          }
        }
      }
    }
  }
  (rows, flat_opts)
}

///|
fn select_resolve_option(
  val : String,
  val_map : Map[String, SelectOption],
  memo_map : Map[String, SelectOption],
  remote : Bool,
  fallback_option : SelectFallbackMode,
) -> SelectOption? {
  if val.is_empty() {
    return None
  }
  match val_map.get(val) {
    Some(opt) => Some(opt)
    None =>
      if remote {
        match memo_map.get(val) {
          Some(opt) => Some(opt)
          None =>
            match fallback_option {
              Default => Some(SelectOption::new(val, val))
              Disabled => None
              Custom(f) => Some({ ..f(val), value: val, })
            }
        }
      } else {
        match fallback_option {
          Default => Some(SelectOption::new(val, val))
          Disabled => None
          Custom(f) => Some({ ..f(val), value: val, })
        }
      }
  }
}

///|
fn select_estimate_tag_width(label : String, closable : Bool) -> Float {
  let chars = input_char_count(label)
  let text_w = input_estimate_prefix_width(label, chars, 12.0)
  text_w + (if closable { (34.0 : Float) } else { (18.0 : Float) })
}

///|
fn select_render_menu_body(
  rows_memo : @ui_reactive.Memo[(Array[SelectMenuRow], Array[SelectOption])],
  highlight_idx : @ui_reactive.Signal[Int32],
  is_selected : (String) -> Bool,
  on_pick : (SelectOption, Bool) -> Unit,
  is_loading : () -> Bool,
  menu_size : @ui_dsl.ControlSize,
  consistent_menu_width : Bool,
  virtual_scroll : Bool,
  max_menu_height : Float,
  show_checkmark : Bool,
  reset_menu_on_options_change : Bool,
  base_tid : String,
  render_label : ((SelectOption, Bool) -> @ui_dsl.Node)?,
  render_group_label : ((String, String) -> @ui_dsl.Node)?,
  render_option : ((String, String) -> @ui_dsl.Node)?,
  render_option_wrapper : ((@ui_dsl.Node, SelectOption, Bool) -> @ui_dsl.Node)?,
  empty : (() -> @ui_dsl.Node)?,
  on_scroll : ((SelectScrollInfo) -> Unit)?,
) -> @ui_dsl.Node {
  let (row_h, font_sz, pad_x, pad_y) = select_menu_row_metrics(menu_size)
  let tint_for = fn(theme : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    widget_color_alpha(theme.accent_primary, 0.14)
  }

  let make_group_header = fn(key : String, label : String) -> @ui_dsl.Node {
    let hdr_content = match render_group_label {
      Some(rf) => rf(key, label)
      None => {
        let grp_txt = @ui_dsl.text(
          label,
          size=11.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=@ui_dsl.use_theme_peek().text_muted,
        )
        @ui_dsl.bind_text_style(grp_txt, fn() {
          let th = @ui_dsl.use_theme()
          {
            font_size: 11.5,
            weight: @ui_protocol.FontWeight::SemiBold,
            color: th.text_muted,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        grp_txt
      }
    }
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::only(
        top=6.0,
        bottom=3.0,
        left=pad_x,
        right=pad_x,
      ),
      align=@ui_protocol.Align::Center,
      children=[hdr_content],
    )
  }

  let make_option_row = fn(
    opt : SelectOption,
    flat_idx : Int32,
    is_creating : Bool,
  ) -> @ui_dsl.Node {
    let t = @ui_dsl.use_theme_peek()
    let opt_dis = opt.disabled
    let opt_val = opt.value
    let opt_label = opt.label
    let is_sel = fn() { is_selected(opt_val) }
    let init_sel = @ui_reactive.untracked(is_sel)
    let row_hov = @ui_reactive.use_signal(false)
    let content_node = match render_label {
      Some(rl) =>
        @ui_dsl.row(
          flex_grow=if consistent_menu_width {
            (1.0 : Float)
          } else {
            (0.0 : Float)
          },
          min_width=@ui_protocol.Size::Px(0.0),
          align=@ui_protocol.Align::Center,
          children=[rl(opt, init_sel)],
        )
      None =>
        match render_option {
          Some(rf) =>
            @ui_dsl.row(
              flex_grow=if consistent_menu_width {
                (1.0 : Float)
              } else {
                (0.0 : Float)
              },
              min_width=@ui_protocol.Size::Px(0.0),
              align=@ui_protocol.Align::Center,
              children=[rf(opt_val, opt_label)],
            )
          None => {
            let item_txt = @ui_dsl.text(
              if is_creating {
                "+ \{opt_label}"
              } else {
                opt_label
              },
              size=font_sz,
              weight=if init_sel {
                @ui_protocol.FontWeight::Medium
              } else {
                @ui_protocol.FontWeight::Regular
              },
              color=match opt.color {
                Some(c) if !opt_dis => c
                _ =>
                  if opt_dis {
                    t.text_muted
                  } else if init_sel {
                    t.accent_primary
                  } else {
                    t.text_primary
                  }
              },
              overflow=if consistent_menu_width {
                @ui_protocol.TextOverflow::Ellipsis
              } else {
                @ui_protocol.TextOverflow::Clip
              },
              animate=@ui_dsl.theme_transition(),
            )
            @ui_dsl.bind_text_style(item_txt, fn() {
              let theme = @ui_dsl.use_theme()
              let sel = is_sel()
              let col = match opt.color {
                Some(c) if !opt_dis => c
                _ =>
                  if opt_dis {
                    theme.text_muted
                  } else if sel {
                    theme.accent_primary
                  } else {
                    theme.text_primary
                  }
              }
              {
                font_size: font_sz,
                weight: if sel {
                  @ui_protocol.FontWeight::Medium
                } else {
                  @ui_protocol.FontWeight::Regular
                },
                color: col,
                align: @ui_protocol.TextAlign::Left,
                monospace: false,
              }
            })
            @ui_dsl.row(
              flex_grow=if consistent_menu_width {
                (1.0 : Float)
              } else {
                (0.0 : Float)
              },
              min_width=@ui_protocol.Size::Px(0.0),
              align=@ui_protocol.Align::Center,
              children=[item_txt],
            )
          }
        }
    }
    let row_children : Array[@ui_dsl.Node] = [content_node]
    if show_checkmark {
      let check_mark = @ui_dsl.text_dyn(
        fn() { if is_sel() { "✓" } else { "" } },
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=t.accent_primary,
        align=@ui_protocol.TextAlign::Right,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(check_mark, fn() {
        let theme = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: theme.accent_primary,
          align: @ui_protocol.TextAlign::Right,
          monospace: false,
        }
      })
      row_children.push(check_mark)
    }
    let item_node = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.cursor(
          if opt_dis {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
      ]),
      width=@ui_protocol.Size::Fill,
      min_height=@ui_protocol.Size::Px(row_h),
      gap=8.0,
      padding=@ui_protocol.Edge::symmetric(vertical=pad_y, horizontal=pad_x),
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::SpaceBetween,
      bg?=if init_sel { Some(tint_for(t)) } else { None },
      radius=t.radius_sm,
      opacity?=if opt_dis { Some((0.48 : Float)) } else { None },
      animate=@ui_dsl.theme_transition(),
      test_id="\{base_tid}-option-\{opt_val}",
      children=row_children,
    )
    @ui_dsl.bind_visual_style(item_node, fn() {
      let theme = @ui_dsl.use_theme()
      let sel = is_sel()
      let is_hi = !opt_dis && (highlight_idx.get() == flat_idx || row_hov.get())
      let bg_c = if sel {
        Some(tint_for(theme))
      } else if is_hi {
        Some(theme.bg_surface_secondary)
      } else {
        None
      }
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: bg_c,
        radius: Some(theme.radius_sm),
      }
    })
    let _ = @ui_reactive.use_effect(fn() {
      let mut opt_bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if opt_dis {
        opt_bits = opt_bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if is_sel() {
        opt_bits = opt_bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(item_node.id(), {
        role: Some(@ui_protocol.A11yRole::MenuItem),
        label: Some(opt_label),
        value: Some(opt_val),
        description: None,
        state_bits: Some(opt_bits),
      })
    })
    if !opt_dis {
      let item_handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => {
            row_hov.set(true)
            highlight_idx.set(flat_idx)
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => row_hov.set(false)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => on_pick(opt, is_creating)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        item_node.id(),
        @ui_protocol.EventKind::PointerEnter,
        item_handler,
      )
      @ui_protocol.emit_bind_event(
        item_node.id(),
        @ui_protocol.EventKind::PointerLeave,
        item_handler,
      )
      @ui_protocol.emit_bind_event(
        item_node.id(),
        @ui_protocol.EventKind::Click,
        item_handler,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(item_handler)
      })
    }
    match render_option_wrapper {
      Some(wrap_fn) => wrap_fn(item_node, opt, init_sel)
      None => item_node
    }
  }

  let render_row_entry = fn(row : SelectMenuRow) -> @ui_dsl.Node {
    match row {
      SelectMenuRow::GroupHeader(key~, label~) => make_group_header(key, label)
      SelectMenuRow::Item(opt~, flat_idx~, is_creating~) =>
        make_option_row(opt, flat_idx, is_creating)
    }
  }

  let loading_banner = @ui_dsl.show(is_loading, fn() {
    let load_txt = @ui_dsl.text(
      "Loading...",
      size=12.5,
      color=@ui_dsl.use_theme_peek().text_muted,
    )
    @ui_dsl.bind_text_style(load_txt, fn() {
      let th = @ui_dsl.use_theme()
      {
        font_size: 12.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: th.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::symmetric(vertical=18.0, horizontal=12.0),
      gap=8.0,
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::Center,
      test_id="\{base_tid}-loading",
      children=[loading_arc_spinner(15.0, 2.0), load_txt],
    )
  })

  let empty_banner = @ui_dsl.show(
    fn() { !is_loading() && rows_memo.get().0.is_empty() },
    fn() {
      let inner = match empty {
        Some(ef) => ef()
        None => {
          let em = @ui_dsl.text(
            "No Data",
            size=12.5,
            color=@ui_dsl.use_theme_peek().text_muted,
          )
          @ui_dsl.bind_text_style(em, fn() {
            let th = @ui_dsl.use_theme()
            {
              font_size: 12.5,
              weight: @ui_protocol.FontWeight::Regular,
              color: th.text_muted,
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          em
        }
      }
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::symmetric(vertical=16.0, horizontal=10.0),
        justify=@ui_protocol.Justify::Center,
        align=@ui_protocol.Align::Center,
        test_id="\{base_tid}-empty",
        children=[inner],
      )
    },
  )

  let use_virtual_memo = @ui_reactive.use_memo(fn() {
    consistent_menu_width && virtual_scroll && rows_memo.get().0.length() > 40
  })

  let list_view = @ui_dsl.show(
    fn() { !is_loading() && !rows_memo.get().0.is_empty() },
    fn() {
      let v_part = @ui_dsl.show(fn() { use_virtual_memo.get() }, fn() {
        let vstate = VirtualListState::new(
          default_height=(row_h + (2.0 : Float)).to_double(),
        )
        if reset_menu_on_options_change {
          let prev_len : Ref[Int32] = Ref(-1)
          let _ = @ui_reactive.use_effect(fn() {
            let n = rows_memo.get().0.length()
            if prev_len.val >= 0 && prev_len.val != n {
              vstate.set_scroll_y(0.0)
            }
            prev_len.val = n
          })
        }
        if on_scroll is Some(cb) {
          let last_y : Ref[Double] = Ref(-1.0)
          let _ = @ui_reactive.use_effect(fn() {
            let sy = vstate.scroll_y.get()
            let total_n = rows_memo.peek().0.length()
            let content_h = Float::from_double(vstate.total_height(total_n))
            if (sy - last_y.val).abs() > 0.5 && last_y.val >= 0.0 {
              let sy_f = Float::from_double(sy)
              cb({
                scroll_y: sy_f,
                viewport_height: max_menu_height,
                content_height: content_h,
                at_bottom: sy_f + max_menu_height >= content_h - (4.0 : Float),
              })
            }
            last_y.val = sy
          })
        }
        virtual_list_dynamic(
          fn() { rows_memo.get().0.length() },
          state=vstate,
          viewport_height=max_menu_height,
          width=@ui_protocol.Size::Fill,
          overscan=4,
          test_id="\{base_tid}-vlist",
          fn(idx) {
            let rows = rows_memo.peek().0
            if idx >= 0 && idx < rows.length() {
              render_row_entry(rows[idx])
            } else {
              @ui_dsl.row(children=[])
            }
          },
        )
      })
      let regular_part = @ui_dsl.show(fn() { !use_virtual_memo.get() }, fn() {
        let items_node = @ui_dsl.for_each(
          fn() { rows_memo.get().0 },
          key=fn(row) {
            match row {
              SelectMenuRow::GroupHeader(key~, ..) => "grp:\{key}"
              SelectMenuRow::Item(opt~, is_creating~, ..) =>
                if is_creating {
                  "create:\{opt.value}"
                } else {
                  "opt:\{opt.value}"
                }
            }
          },
          render_row_entry,
          gap=2.0,
        )
        @ui_protocol.emit_set_layout(items_node.id(), {
          ..@ui_protocol.LayoutStyle::empty(),
          width: Some(@ui_protocol.Size::Fill),
          align: Some(@ui_protocol.Align::Stretch),
        })
        let inner_col = @ui_dsl.column(
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Stretch,
          children=[items_node],
        )
        let scroller = @ui_dsl.scroll_container(
          style=@ui_dsl.Style::of([
            @ui_dsl.max_height(@ui_protocol.Size::Px(max_menu_height)),
            @ui_dsl.align(@ui_protocol.Align::Stretch),
          ]),
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Auto,
          test_id="\{base_tid}-scroll",
          children=[inner_col],
        )
        if reset_menu_on_options_change {
          let prev_len : Ref[Int32] = Ref(-1)
          let _ = @ui_reactive.use_effect(fn() {
            let n = rows_memo.get().0.length()
            if prev_len.val >= 0 && prev_len.val != n {
              @ui_protocol.scroll_to(scroller.id(), 0.0, 0.0, smooth=false)
            }
            prev_len.val = n
          })
        }
        if on_scroll is Some(cb) {
          let scroll_rect = @ui_dsl.use_node_rect(scroller)
          let inner_rect = @ui_dsl.use_node_rect(inner_col)
          let shid = @ui_protocol.register_handler(fn(evt) {
            if evt is @ui_protocol.EventFrame::Scroll(scroll_y~, ..) {
              let sy = if scroll_y < (0.0 : Float) {
                (0.0 : Float)
              } else {
                scroll_y
              }
              let sr = scroll_rect.peek()
              let ir = inner_rect.peek()
              let vp_h = if sr.height > (1.0 : Float) {
                sr.height
              } else {
                max_menu_height
              }
              let est_content_h = Float::from_int(rows_memo.peek().0.length()) *
                (row_h + (2.0 : Float))
              let content_h = if ir.height > (1.0 : Float) {
                ir.height
              } else {
                est_content_h
              }
              cb({
                scroll_y: sy,
                viewport_height: vp_h,
                content_height: content_h,
                at_bottom: sy + vp_h >= content_h - (4.0 : Float),
              })
            }
          })
          @ui_protocol.emit_bind_event(
            scroller.id(),
            @ui_protocol.EventKind::Scroll,
            shid,
          )
          @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(shid) })
        }
        scroller
      })
      @ui_protocol.emit_set_layout(v_part.id(), {
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Fill),
      })
      @ui_protocol.emit_set_layout(regular_part.id(), {
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Fill),
      })
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Stretch,
        children=[v_part, regular_part],
      )
    },
  )
  @ui_protocol.emit_set_layout(loading_banner.id(), {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Fill),
  })
  @ui_protocol.emit_set_layout(list_view.id(), {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Fill),
  })
  @ui_protocol.emit_set_layout(empty_banner.id(), {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Fill),
  })

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Stretch,
    children=[loading_banner, list_view, empty_banner],
  )
}

///|
/// Controlled single-select dropdown (`A11yRole::ComboBox`) aligned with Naive UI `NSelect`.
/// Supports flat & grouped options, reactive `options_fn`, virtual scrolling for 42,000+
/// items, `consistent_menu_width`, `size` & `menu_size`, `status`, `clearable`, `filterable`
/// + custom `filter`, `remote` async search + `loading`/`loading_signal`, dynamic `tag`
/// creation (`on_create`, `clear_created_options_on_clear`), `fallback_option`, custom
/// `render_label`/`render_group_label`/`render_option`/`render_option_wrapper`/`render_tag`/
/// `render_arrow`, `header`/`action`/`empty` slots, `on_scroll` infinite loading,
/// `reset_menu_on_options_change`, `show`/`show_menu`/`show_arrow`/`show_checkmark`/
/// `show_on_focus`/`keyboard`/`placement`, and imperative `SelectController`.
pub fn select(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  options_fn? : () -> Array[SelectOptionEntry],
  placeholder~ : String = "Select...",
  width~ : Float = 220.0,
  fill_width~ : Bool = false,
  size? : @ui_dsl.ControlSize,
  menu_size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  clearable~ : Bool = false,
  clear_created_options_on_clear~ : Bool = true,
  filterable~ : Bool = false,
  filter? : (String, SelectOption) -> Bool,
  remote~ : Bool = false,
  loading~ : Bool = false,
  loading_signal? : @ui_reactive.Signal[Bool],
  tag~ : Bool = false,
  on_create? : (String) -> SelectOption,
  fallback_option~ : SelectFallbackMode = SelectFallbackMode::Default,
  consistent_menu_width~ : Bool = true,
  virtual_scroll~ : Bool = true,
  max_menu_height~ : Float = 256.0,
  show? : @ui_reactive.Signal[Bool],
  show_menu~ : Bool = true,
  show_arrow~ : Bool = true,
  show_checkmark~ : Bool = true,
  show_on_focus~ : Bool = false,
  keyboard~ : Bool = true,
  reset_menu_on_options_change~ : Bool = true,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::BottomStart,
  disabled_values~ : Array[String] = [],
  groups~ : Array[(String, Array[(String, String)])] = [],
  render_label? : (SelectOption, Bool) -> @ui_dsl.Node,
  render_group_label? : (String, String) -> @ui_dsl.Node,
  render_option? : (String, String) -> @ui_dsl.Node,
  render_option_wrapper? : (@ui_dsl.Node, SelectOption, Bool) -> @ui_dsl.Node,
  render_tag? : (SelectOption, () -> Unit) -> @ui_dsl.Node,
  render_arrow? : (Bool) -> @ui_dsl.Node,
  header? : () -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  empty? : () -> @ui_dsl.Node,
  controller? : SelectController,
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
  on_update_value? : (String, SelectOption?) -> Unit,
  on_search? : (String) -> Unit,
  on_clear? : () -> Unit,
  on_focus? : () -> Unit,
  on_blur? : () -> Unit,
  on_update_show? : (Bool) -> Unit,
  on_scroll? : (SelectScrollInfo) -> Unit,
) -> @ui_dsl.Node {
  let (eff_size, eff_status, eff_disabled) = resolve_form_control(
    size, status, disabled,
  )
  let eff_menu_size = match menu_size {
    Some(ms) => ms
    None => eff_size
  }
  let base_tid = match test_id {
    Some(tid) => tid
    None => "select"
  }
  let t0 = @ui_dsl.use_theme_peek()
  let box_w = if width < (80.0 : Float) { (80.0 : Float) } else { width }
  let box_h = eff_size.height(t0)
  let font_sz = eff_size.font_size(t0)
  let rad = eff_size.radius(t0)
  let open = match show {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let hovered = @ui_reactive.use_signal(false)
  let select_focused = @ui_reactive.use_signal(false)
  let filter_query = @ui_reactive.use_signal("")
  let highlight_idx = @ui_reactive.use_signal(-1)
  let created_options : @ui_reactive.Signal[Array[SelectOption]] = @ui_reactive.use_signal([],
  )
  let being_created : @ui_reactive.Signal[SelectOption?] = @ui_reactive.use_signal(
    None,
  )
  let memo_val_opt_map : Map[String, SelectOption] = Map([])
  let suppress_next_trigger_click : Ref[Bool] = Ref(false)
  let trigger_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)
  let search_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)

  let is_loading = fn() -> Bool {
    if loading {
      true
    } else {
      match loading_signal {
        Some(ls) => ls.get()
        None => false
      }
    }
  }

  let static_entries = select_build_base_entries(
    options, groups, disabled_values,
  )
  let entries_memo = @ui_reactive.use_memo(fn() -> Array[SelectOptionEntry] {
    match options_fn {
      Some(f) => f()
      None => static_entries
    }
  })
  let val_map_memo = @ui_reactive.use_memo(fn() -> Map[String, SelectOption] {
    if !open.get() && selected.get().is_empty() {
      return Map([])
    }
    let entries = entries_memo.get()
    let created = created_options.get()
    let m = select_collect_val_map(entries, created, disabled_values)
    if remote {
      let cur = selected.peek()
      if m.get(cur) is Some(opt) {
        memo_val_opt_map[cur] = opt
      }
    }
    m
  })
  let rows_memo = @ui_reactive.use_memo(fn() -> (
    Array[SelectMenuRow],
    Array[SelectOption],
  ) {
    if !open.get() {
      return ([], [])
    }
    let entries = entries_memo.get()
    let created = created_options.get()
    let bc = being_created.get()
    let q = filter_query.get()
    select_build_menu_rows(
      entries, created, bc, disabled_values, remote, filterable, q, filter,
    )
  })

  let resolve_selected = fn(val : String) -> SelectOption? {
    select_resolve_option(
      val,
      val_map_memo.get(),
      memo_val_opt_map,
      remote,
      fallback_option,
    )
  }
  let resolve_selected_peek = fn(val : String) -> SelectOption? {
    select_resolve_option(
      val,
      val_map_memo.peek(),
      memo_val_opt_map,
      remote,
      fallback_option,
    )
  }

  let set_open = fn(next : Bool) {
    let eff_next = if !show_menu || eff_disabled { false } else { next }
    if open.peek() != eff_next {
      open.set(eff_next)
      if on_update_show is Some(cb) {
        cb(eff_next)
      }
    }
  }
  let close_menu = fn() {
    set_open(false)
    filter_query.set("")
    being_created.set(None)
    highlight_idx.set(-1)
  }
  let open_menu = fn() {
    if !eff_disabled && show_menu {
      set_open(true)
      if filterable {
        @ui_dsl.next_frame(fn() {
          if search_id_ref.val is Some(sid) {
            @ui_protocol.request_focus(sid)
          }
        })
      }
    }
  }

  let handle_search_input = fn(raw : String) {
    if on_search is Some(cb) {
      cb(raw)
    }
    if tag && !remote {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() {
        being_created.set(None)
      } else {
        let candidate = match on_create {
          Some(cf) => cf(trimmed)
          None => SelectOption::new(trimmed, trimmed)
        }
        if select_has_value_or_label(
            entries_memo.peek(),
            created_options.peek(),
            candidate.value,
            candidate.label,
          ) {
          being_created.set(None)
        } else {
          being_created.set(Some(candidate))
        }
      }
    }
  }

  let commit_pick = fn(opt : SelectOption, is_creating : Bool) {
    if opt.disabled || eff_disabled {
      return
    }
    if tag && !remote {
      if is_creating {
        created_options.set([opt])
        being_created.set(None)
      } else {
        let cur_created = created_options.peek()
        let mut found : SelectOption? = None
        for co in cur_created {
          if co.value == opt.value {
            found = Some(co)
          }
        }
        match found {
          Some(co) => created_options.set([co])
          None => if !cur_created.is_empty() { created_options.set([]) }
        }
      }
    }
    if remote {
      memo_val_opt_map[opt.value] = opt
    }
    selected.set(opt.value)
    close_menu()
    on_change(opt.value)
    if on_update_value is Some(cb) {
      cb(opt.value, Some(opt))
    }
  }

  let do_clear = fn() {
    if tag && !remote && clear_created_options_on_clear {
      created_options.set([])
    }
    being_created.set(None)
    selected.set("")
    close_menu()
    if on_clear is Some(cb) {
      cb()
    }
    on_change("")
    if on_update_value is Some(cb) {
      cb("", None)
    }
  }

  let has_resolved_selection = fn() -> Bool {
    resolve_selected(selected.get()) is Some(_)
  }

  let trigger_display : @ui_dsl.Node = match render_tag {
    Some(rt) =>
      @ui_dsl.row(
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        align=@ui_protocol.Align::Center,
        children=[
          @ui_dsl.show(fn() { !has_resolved_selection() }, fn() {
            let ph = @ui_dsl.text(
              placeholder,
              size=font_sz,
              color=@ui_dsl.use_theme_peek().text_muted,
              overflow=@ui_protocol.TextOverflow::Ellipsis,
              animate=@ui_dsl.theme_transition(),
            )
            @ui_dsl.bind_text_style(ph, fn() {
              let th = @ui_dsl.use_theme()
              {
                font_size: font_sz,
                weight: @ui_protocol.FontWeight::Regular,
                color: th.text_muted,
                align: @ui_protocol.TextAlign::Left,
                monospace: false,
              }
            })
            ph
          }),
          @ui_dsl.for_each(
            fn() {
              match resolve_selected(selected.get()) {
                Some(opt) => [opt]
                None => []
              }
            },
            key=fn(o) { o.value },
            fn(opt) { rt(opt, do_clear) },
          ),
        ],
      )
    None => {
      let init_opt = @ui_reactive.untracked(fn() {
        resolve_selected_peek(selected.peek())
      })
      let trigger_label = @ui_dsl.text_dyn(
        fn() {
          match resolve_selected(selected.get()) {
            Some(opt) => opt.label
            None => placeholder
          }
        },
        size=font_sz,
        color=if init_opt is Some(_) { t0.text_primary } else { t0.text_muted },
        overflow=@ui_protocol.TextOverflow::Ellipsis,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(trigger_label, fn() {
        let t = @ui_dsl.use_theme()
        let matched = has_resolved_selection()
        {
          font_size: font_sz,
          weight: @ui_protocol.FontWeight::Regular,
          color: if matched {
            t.text_primary
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      @ui_dsl.row(
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        align=@ui_protocol.Align::Center,
        children=[trigger_label],
      )
    }
  }

  let clear_btn = @ui_dsl.show(
    fn() { clearable && !eff_disabled && has_resolved_selection() },
    fn() {
      let x_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(x_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let cbtn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id?=test_id.map(fn(p) { "\{p}-clear" }),
        children=[x_txt],
      )
      @ui_base.headless_button(cbtn, "Clear selection", on_press=fn() {
        suppress_next_trigger_click.val = true
        do_clear()
      })
    },
  )

  let suffix_indicator : @ui_dsl.Node = @ui_dsl.row(
    align=@ui_protocol.Align::Center,
    children=[
      @ui_dsl.show(is_loading, fn() { loading_arc_spinner(14.0, 1.8) }),
      @ui_dsl.show(fn() { !is_loading() && show_arrow }, fn() {
        match render_arrow {
          Some(ra) =>
            @ui_dsl.for_each(
              fn() { [open.get()] },
              key=fn(is_op) { if is_op { "open" } else { "closed" } },
              fn(is_op) { ra(is_op) },
            )
          None => {
            let chevron = @ui_dsl.text_dyn(
              fn() { if open.get() { "▴" } else { "▾" } },
              size=12.0,
              color=@ui_dsl.use_theme_peek().text_muted,
              align=@ui_protocol.TextAlign::Center,
              animate=@ui_dsl.theme_transition(),
            )
            @ui_dsl.bind_text_style(chevron, fn() {
              let t = @ui_dsl.use_theme()
              {
                font_size: 12.0,
                weight: @ui_protocol.FontWeight::Regular,
                color: t.text_muted,
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            chevron
          }
        }
      }),
    ],
  )

  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if eff_disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    width=if fill_width {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(box_w)
    },
    height=if render_tag is Some(_) {
      @ui_protocol.Size::Auto
    } else {
      @ui_protocol.Size::Px(box_h)
    },
    min_height=@ui_protocol.Size::Px(box_h),
    gap=8.0,
    padding=if render_tag is Some(_) {
      @ui_protocol.Edge::symmetric(vertical=3.0, horizontal=12.0)
    } else {
      @ui_protocol.Edge::symmetric(vertical=0.0, horizontal=12.0)
    },
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=rad,
    border_width=1.0,
    border_color=t0.border,
    opacity?=if eff_disabled { Some((0.5 : Float)) } else { None },
    animate=@ui_protocol.Transition::snappy(),
    test_id?,
    children=[
      trigger_display,
      @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
        clear_btn, suffix_indicator,
      ]),
    ],
  )
  trigger_id_ref.val = Some(trigger.id())

  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = !eff_disabled && open.get()
    let is_foc = !eff_disabled && (is_open || select_focused.get())
    let is_hov = !eff_disabled && hovered.get()
    let st = eff_status()
    let (bc, ring_c) = match st {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (
          if eff_disabled {
            t.border
          } else if is_foc {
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
      radius: Some(rad),
      border_width: Some(if is_foc { (1.5 : Float) } else { (1.0 : Float) }),
      border_color: Some(bc),
      shadow: Some(t.focus_ring_shadow(is_foc, color=ring_c)),
      opacity: Some(if eff_disabled { (0.5 : Float) } else { (1.0 : Float) }),
    }
  })

  if controller is Some(ctrl) {
    ctrl.focus_fn.val = fn() {
      if !eff_disabled {
        select_focused.set(true)
        if trigger_id_ref.val is Some(tid) {
          @ui_protocol.request_focus(tid)
        }
        if on_focus is Some(cb) {
          cb()
        }
        if show_on_focus {
          open_menu()
        }
      }
    }
    ctrl.blur_fn.val = fn() {
      select_focused.set(false)
      close_menu()
      if on_blur is Some(cb) {
        cb()
      }
    }
    ctrl.focus_input_fn.val = fn() {
      if !eff_disabled && filterable {
        if search_id_ref.val is Some(sid) {
          @ui_protocol.request_focus(sid)
        } else if trigger_id_ref.val is Some(tid) {
          @ui_protocol.request_focus(tid)
        }
      }
    }
    ctrl.blur_input_fn.val = fn() {
      select_focused.set(false)
      if on_blur is Some(cb) {
        cb()
      }
    }
    ctrl.open_fn.val = open_menu
    ctrl.close_fn.val = close_menu
  }

  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let cur_label = match resolve_selected(selected.get()) {
      Some(opt) => opt.label
      None => placeholder
    }
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if eff_disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some(placeholder),
      value: Some(cur_label),
      description: None,
      state_bits: Some(bits),
    })
  })

  let move_highlight = fn(delta : Int32) {
    let opts = rows_memo.peek().1
    let total = opts.length()
    if total <= 0 {
      return
    }
    let cur = highlight_idx.peek()
    let mut next = if cur < 0 {
      if delta > 0 {
        0
      } else {
        total - 1
      }
    } else {
      (cur + delta + total) % total
    }
    for _ in 0..<total {
      if !opts[next].disabled {
        highlight_idx.set(next)
        return
      }
      next = (next + delta + total) % total
    }
  }

  let activate_highlighted = fn() {
    let opts = rows_memo.peek().1
    let hi = highlight_idx.peek()
    let idx = if hi >= 0 && hi < opts.length() {
      hi
    } else if opts.length() > 0 && tag && being_created.peek() is Some(_) {
      0
    } else {
      -1
    }
    if idx >= 0 && idx < opts.length() {
      let opt = opts[idx]
      let is_cr = match being_created.peek() {
        Some(bc) => bc.value == opt.value
        None => false
      }
      commit_pick(opt, is_cr)
    } else {
      close_menu()
    }
  }

  if !eff_disabled {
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
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if suppress_next_trigger_click.val {
            suppress_next_trigger_click.val = false
          } else if open.peek() {
            close_menu()
          } else {
            open_menu()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if keyboard {
            if key_code == @ui_protocol.KEY_DOWN {
              if !open.peek() {
                open_menu()
              }
              move_highlight(1)
            } else if key_code == @ui_protocol.KEY_UP {
              if !open.peek() {
                open_menu()
              }
              move_highlight(-1)
            } else if key_code == @ui_protocol.KEY_ENTER {
              if open.peek() {
                activate_highlighted()
              } else {
                open_menu()
              }
            } else if key_code == @ui_protocol.KEY_SPACE {
              if open.peek() {
                close_menu()
              } else {
                open_menu()
              }
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              close_menu()
            }
          }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => {
          select_focused.set(is_foc)
          if is_foc {
            if on_focus is Some(cb) {
              cb()
            }
            if show_on_focus {
              open_menu()
            }
          } else if on_blur is Some(cb) {
            cb()
          }
        }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      handler,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      handler,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::FocusChange,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }

  let backdrop_tid = match test_id {
    Some(prefix_tid) => Some("\{prefix_tid}-backdrop")
    None => None
  }
  let backdrop_layer = @ui_dsl.show(fn() { show_menu && open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=689,
      test_id?=backdrop_tid,
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          close_menu()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => close_menu()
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

  let popup = @ui_dsl.show(
    fn() { show_menu && open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      let trig_rect = @ui_dsl.use_node_rect(trigger)
      let t = @ui_dsl.use_theme_peek()
      let menu_children : Array[@ui_dsl.Node] = []
      if header is Some(render_hdr) {
        menu_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0),
            align=@ui_protocol.Align::Center,
            children=[render_hdr()],
          ),
        )
        menu_children.push(divider())
      }
      if filterable {
        let search_node = text_input_impl(
          filter_query,
          placeholder=if tag && !remote {
            "Filter or create..."
          } else {
            placeholder
          },
          disabled=false,
          read_only=false,
          secret=false,
          size=InputSize::Small,
          status_fn=fn() { InputStatus::Default },
          round=false,
          clearable=false,
          loading=false,
          show_count=false,
          width=@ui_protocol.Size::Fill,
          borderless=false,
          test_id="\{base_tid}-search",
          on_input=handle_search_input,
          on_key_down=fn(key_code, _mods) {
            if !keyboard {
              return false
            }
            if key_code == @ui_protocol.KEY_DOWN {
              move_highlight(1)
              true
            } else if key_code == @ui_protocol.KEY_UP {
              move_highlight(-1)
              true
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              close_menu()
              true
            } else {
              false
            }
          },
          on_submit=fn(_) { activate_highlighted() },
        )
        search_id_ref.val = Some(search_node.id())
        @ui_reactive.on_cleanup(fn() { search_id_ref.val = None })
        menu_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::only(
              top=2.0,
              bottom=4.0,
              left=2.0,
              right=2.0,
            ),
            children=[search_node],
          ),
        )
      }
      let body = select_render_menu_body(
        rows_memo,
        highlight_idx,
        fn(v) { selected.get() == v },
        commit_pick,
        is_loading,
        eff_menu_size,
        consistent_menu_width,
        virtual_scroll,
        max_menu_height,
        show_checkmark,
        reset_menu_on_options_change,
        base_tid,
        render_label,
        render_group_label,
        render_option,
        render_option_wrapper,
        empty,
        on_scroll,
      )
      menu_children.push(body)
      if action is Some(render_act) {
        menu_children.push(divider())
        menu_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0),
            align=@ui_protocol.Align::Center,
            children=[render_act()],
          ),
        )
      }

      let menu_tid = match test_id {
        Some(prefix_tid) => Some("\{prefix_tid}-menu")
        None => None
      }
      let menu_shadow = @ui_protocol.BoxShadow::new(
        offset_y=8.0,
        blur=20.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.28),
      )
      let menu = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=box_h + (6.0 : Float),
        left=0.0,
        z_index=690,
        width=if consistent_menu_width {
          @ui_protocol.Size::Px(box_w)
        } else {
          @ui_protocol.Size::Auto
        },
        align=@ui_protocol.Align::Stretch,
        style=@ui_dsl.Style::of([
          @ui_dsl.min_width(@ui_protocol.Size::Px(box_w)),
        ]),
        padding=@ui_protocol.Edge::all(4.0),
        gap=2.0,
        bg=t.bg_surface_elevated,
        radius=t.radius_md,
        border_width=1.0,
        border_color=t.border_subtle,
        shadow=menu_shadow,
        test_id?=menu_tid,
        children=menu_children,
      )
      let menu_rect = @ui_dsl.use_node_rect(menu)
      let menu_size = @ui_reactive.use_memo(fn() {
        let mr = menu_rect.get()
        (mr.width, mr.height)
      })
      @ui_dsl.bind_layout_style(menu, fn() {
        let r = trig_rect.get()
        let (mr_w, mr_h) = menu_size.get()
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
        let anchor_w = if r.width > (1.0 : Float) { r.width } else { box_w }
        let row_cnt = rows_memo.get().0.length()
        let est_h : Float = if mr_h > (8.0 : Float) {
          mr_h
        } else if row_cnt > 7 {
          max_menu_height + (24.0 : Float)
        } else {
          Float::from_int(if row_cnt == 0 { 2 } else { row_cnt }) *
          (34.0 : Float) +
          (if filterable { (48.0 : Float) } else { (16.0 : Float) }) +
          (if header is Some(_) { (36.0 : Float) } else { (0.0 : Float) }) +
          (if action is Some(_) { (36.0 : Float) } else { (0.0 : Float) })
        }
        let float_w = if consistent_menu_width {
          anchor_w
        } else if mr_w > anchor_w {
          mr_w
        } else {
          anchor_w
        }
        let pos = @ui_base.compute_floating_position(
          anchor=r,
          floating_width=float_w,
          floating_height=est_h,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement~,
          offset=6.0,
        )
        if consistent_menu_width {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            left: Some(pos.x),
            top: Some(pos.y),
            width: Some(@ui_protocol.Size::Px(anchor_w)),
            min_width: Some(@ui_protocol.Size::Px(anchor_w)),
          }
        } else {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            left: Some(pos.x),
            top: Some(pos.y),
            width: Some(@ui_protocol.Size::Auto),
            min_width: Some(@ui_protocol.Size::Px(anchor_w)),
          }
        }
      })
      @ui_dsl.bind_visual_style(menu, fn() {
        let theme = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(theme.bg_surface_elevated),
          radius: Some(theme.radius_md),
          border_width: Some(1.0),
          border_color: Some(theme.border_subtle),
          shadow: Some(menu_shadow),
        }
      })
      @ui_protocol.emit_set_semantics(menu.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(placeholder),
      })
      let menu_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => close_menu()
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        menu.id(),
        @ui_protocol.EventKind::Click,
        menu_hid,
      )
      @ui_protocol.emit_bind_event(
        menu.id(),
        @ui_protocol.EventKind::KeyDown,
        menu_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(menu_hid) })
      @ui_dsl.animate_enter(
        menu,
        from_opacity=0.0,
        from_ty=-8.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.18,
          bounce=0.08,
        ),
      )
      menu
    },
  )

  @ui_dsl.column(
    width=if fill_width {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(box_w)
    },
    position=@ui_protocol.PositionMode::Relative,
    children=[trigger, backdrop_layer, popup],
  )
}

///|
/// Production Multi-Select dropdown (`A11yRole::ComboBox`) aligned with Naive UI
/// `NSelect[multiple=true]`. Supports removable tag pills, fixed or single-line
/// `Responsive` `max_tag_count_mode` with hover overflow popover, `clearable`,
/// `searchable`/`filterable` + custom `filter`, `remote` async search + `loading`/
/// `loading_signal` + `clear_filter_after_select`, dynamic `tag`/`tag_creatable`
/// (`on_create`, `clear_created_options_on_clear`), inline Tag Input mode
/// (`show_menu=false`, `show_arrow=false`), `fallback_option`, virtual scroll for
/// 42,000+ options, `consistent_menu_width`, custom `render_tag`/`render_label`/
/// `render_group_label`/`render_option`/`render_option_wrapper`/`render_arrow`,
/// `header`/`action`/`empty` slots, `on_scroll`, and `SelectController`.
pub fn multi_select(
  selected : @ui_reactive.Signal[Array[String]],
  options : Array[(String, String)],
  options_fn? : () -> Array[SelectOptionEntry],
  placeholder~ : String = "Select items...",
  size? : @ui_dsl.ControlSize,
  menu_size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  clearable~ : Bool = true,
  clear_created_options_on_clear~ : Bool = true,
  clear_filter_after_select~ : Bool = true,
  searchable~ : Bool = true,
  filterable? : Bool,
  filter? : (String, SelectOption) -> Bool,
  remote~ : Bool = false,
  loading~ : Bool = false,
  loading_signal? : @ui_reactive.Signal[Bool],
  max_tag_count~ : Int32 = 3,
  max_tag_count_mode? : SelectMaxTagCount,
  max_selection? : Int32,
  tag_creatable~ : Bool = false,
  tag~ : Bool = false,
  on_create? : (String) -> SelectOption,
  fallback_option~ : SelectFallbackMode = SelectFallbackMode::Default,
  consistent_menu_width~ : Bool = true,
  virtual_scroll~ : Bool = true,
  max_menu_height~ : Float = 256.0,
  show? : @ui_reactive.Signal[Bool],
  show_menu~ : Bool = true,
  show_arrow~ : Bool = true,
  show_checkmark~ : Bool = true,
  show_on_focus~ : Bool = false,
  keyboard~ : Bool = true,
  reset_menu_on_options_change~ : Bool = true,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::BottomStart,
  disabled_values~ : Array[String] = [],
  groups~ : Array[(String, Array[(String, String)])] = [],
  render_label? : (SelectOption, Bool) -> @ui_dsl.Node,
  render_group_label? : (String, String) -> @ui_dsl.Node,
  render_option? : (String, String) -> @ui_dsl.Node,
  render_option_wrapper? : (@ui_dsl.Node, SelectOption, Bool) -> @ui_dsl.Node,
  render_tag? : (SelectOption, () -> Unit) -> @ui_dsl.Node,
  render_arrow? : (Bool) -> @ui_dsl.Node,
  header? : () -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  empty? : () -> @ui_dsl.Node,
  controller? : SelectController,
  disabled~ : Bool = false,
  width~ : Float = 280.0,
  fill_width~ : Bool = false,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
  on_update_values? : (Array[String], Array[SelectOption]) -> Unit,
  on_search? : (String) -> Unit,
  on_clear? : () -> Unit,
  on_focus? : () -> Unit,
  on_blur? : () -> Unit,
  on_update_show? : (Bool) -> Unit,
  on_scroll? : (SelectScrollInfo) -> Unit,
) -> @ui_dsl.Node {
  let (eff_size, eff_status, eff_disabled) = resolve_form_control(
    size, status, disabled,
  )
  let eff_menu_size = match menu_size {
    Some(ms) => ms
    None => eff_size
  }
  let eff_filterable = match filterable {
    Some(f) => f
    None => searchable
  }
  let eff_tag = tag || tag_creatable
  let eff_max_mode = match max_tag_count_mode {
    Some(m) => m
    None =>
      if max_tag_count <= 0 {
        SelectMaxTagCount::Unlimited
      } else {
        SelectMaxTagCount::Fixed(max_tag_count)
      }
  }
  let base_tid = match test_id {
    Some(tid) => tid
    None => "multi-select"
  }
  let box_w = if width < (140.0 : Float) { (140.0 : Float) } else { width }
  let open = match show {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let search_query = @ui_reactive.use_signal("")
  let highlight_idx = @ui_reactive.use_signal(-1)
  let created_options : @ui_reactive.Signal[Array[SelectOption]] = @ui_reactive.use_signal([],
  )
  let being_created : @ui_reactive.Signal[SelectOption?] = @ui_reactive.use_signal(
    None,
  )
  let memo_val_opt_map : Map[String, SelectOption] = Map([])
  let suppress_next_trigger_click : Ref[Bool] = Ref(false)
  let trigger_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)
  let search_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)

  let is_loading = fn() -> Bool {
    if loading {
      true
    } else {
      match loading_signal {
        Some(ls) => ls.get()
        None => false
      }
    }
  }

  let static_entries = select_build_base_entries(
    options, groups, disabled_values,
  )
  let entries_memo = @ui_reactive.use_memo(fn() -> Array[SelectOptionEntry] {
    match options_fn {
      Some(f) => f()
      None => static_entries
    }
  })
  let val_map_memo = @ui_reactive.use_memo(fn() -> Map[String, SelectOption] {
    if !open.get() && selected.get().is_empty() {
      return Map([])
    }
    let entries = entries_memo.get()
    let created = created_options.get()
    let m = select_collect_val_map(entries, created, disabled_values)
    if remote {
      for v in selected.peek() {
        if m.get(v) is Some(opt) {
          memo_val_opt_map[v] = opt
        }
      }
    }
    m
  })
  let rows_memo = @ui_reactive.use_memo(fn() -> (
    Array[SelectMenuRow],
    Array[SelectOption],
  ) {
    if !open.get() {
      return ([], [])
    }
    let entries = entries_memo.get()
    let created = created_options.get()
    let bc = being_created.get()
    let q = search_query.get()
    select_build_menu_rows(
      entries, created, bc, disabled_values, remote, eff_filterable, q, filter,
    )
  })

  let resolve_selected_options = fn(
    vals : Array[String],
  ) -> Array[SelectOption] {
    let vmap = val_map_memo.get()
    let out : Array[SelectOption] = Array(capacity=vals.length())
    for v in vals {
      if select_resolve_option(
          v, vmap, memo_val_opt_map, remote, fallback_option,
        )
        is Some(opt) {
        out.push(opt)
      }
    }
    out
  }
  let resolve_selected_options_peek = fn(
    vals : Array[String],
  ) -> Array[SelectOption] {
    let vmap = val_map_memo.peek()
    let out : Array[SelectOption] = Array(capacity=vals.length())
    for v in vals {
      if select_resolve_option(
          v, vmap, memo_val_opt_map, remote, fallback_option,
        )
        is Some(opt) {
        out.push(opt)
      }
    }
    out
  }

  let emit_values = fn(next : Array[String]) {
    selected.set(next)
    on_change(next)
    if on_update_values is Some(cb) {
      cb(next, resolve_selected_options_peek(next))
    }
  }

  let sanitize_values = fn(cur : Array[String]) -> Array[String] {
    match fallback_option {
      SelectFallbackMode::Disabled => {
        let vmap = val_map_memo.peek()
        let kept : Array[String] = []
        for v in cur {
          if vmap.contains(v) || (remote && memo_val_opt_map.contains(v)) {
            kept.push(v)
          }
        }
        kept
      }
      _ => cur.copy()
    }
  }

  let toggle_option = fn(opt : SelectOption, is_creating : Bool) {
    if opt.disabled || eff_disabled || disabled_values.contains(opt.value) {
      return
    }
    if eff_tag && !remote && is_creating {
      let cur_cr = created_options.peek().copy()
      cur_cr.push(opt)
      created_options.set(cur_cr)
      being_created.set(None)
    }
    if remote {
      memo_val_opt_map[opt.value] = opt
    }
    let cur = sanitize_values(selected.peek())
    let next : Array[String] = []
    let mut found = false
    for s in cur {
      if s == opt.value {
        found = true
      } else {
        next.push(s)
      }
    }
    if found {
      if eff_tag && !remote {
        let kept_cr : Array[SelectOption] = []
        for co in created_options.peek() {
          if co.value != opt.value {
            kept_cr.push(co)
          }
        }
        created_options.set(kept_cr)
      }
      if clear_filter_after_select {
        search_query.set("")
        being_created.set(None)
      }
    } else {
      let allowed = match max_selection {
        Some(lim) => cur.length() < lim
        None => true
      }
      if !allowed {
        return
      }
      next.push(opt.value)
      if clear_filter_after_select {
        search_query.set("")
        being_created.set(None)
      }
    }
    emit_values(next)
  }

  let remove_value = fn(val : String) {
    if eff_disabled {
      return
    }
    let cur = sanitize_values(selected.peek())
    let next : Array[String] = []
    for s in cur {
      if s != val {
        next.push(s)
      }
    }
    if eff_tag && !remote {
      let kept_cr : Array[SelectOption] = []
      for co in created_options.peek() {
        if co.value != val {
          kept_cr.push(co)
        }
      }
      created_options.set(kept_cr)
    }
    emit_values(next)
  }

  let set_open = fn(next : Bool) {
    let eff_next = if !show_menu || eff_disabled { false } else { next }
    if open.peek() != eff_next {
      open.set(eff_next)
      if on_update_show is Some(cb) {
        cb(eff_next)
      }
    }
  }
  let close_popup = fn() {
    set_open(false)
    search_query.set("")
    being_created.set(None)
    highlight_idx.set(-1)
  }
  let open_popup = fn() {
    if !eff_disabled && show_menu {
      set_open(true)
      if eff_filterable {
        @ui_dsl.next_frame(fn() {
          if search_id_ref.val is Some(sid) {
            @ui_protocol.request_focus(sid)
          }
        })
      }
    }
  }

  let handle_search_input = fn(raw : String) {
    if on_search is Some(cb) {
      cb(raw)
    }
    if eff_tag && !remote {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() {
        being_created.set(None)
      } else {
        let candidate = match on_create {
          Some(cf) => cf(trimmed)
          None => SelectOption::new(trimmed, trimmed)
        }
        if select_has_value_or_label(
            entries_memo.peek(),
            created_options.peek(),
            candidate.value,
            candidate.label,
          ) {
          being_created.set(None)
        } else {
          being_created.set(Some(candidate))
        }
      }
    }
  }

  let commit_inline_tag = fn(raw : String) {
    let trimmed = raw.trim().to_owned()
    if trimmed.is_empty() {
      return
    }
    let candidate = match on_create {
      Some(cf) => cf(trimmed)
      None => SelectOption::new(trimmed, trimmed)
    }
    let cur = selected.peek()
    if !cur.contains(candidate.value) {
      toggle_option(candidate, true)
    }
    search_query.set("")
    being_created.set(None)
  }

  let do_clear_all = fn() {
    if eff_tag && !remote && clear_created_options_on_clear {
      created_options.set([])
    }
    being_created.set(None)
    emit_values([])
    if on_clear is Some(cb) {
      cb()
    }
  }

  let t0 = @ui_dsl.use_theme_peek()
  let trig_width_sig : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    box_w,
  )
  let resolved_selected_memo = @ui_reactive.use_memo(fn() -> Array[SelectOption] {
    resolve_selected_options(selected.get())
  })
  let visible_count_memo = @ui_reactive.use_memo(fn() -> Int32 {
    let arr = resolved_selected_memo.get()
    let total = arr.length()
    match eff_max_mode {
      SelectMaxTagCount::Unlimited => total
      SelectMaxTagCount::Fixed(n) => {
        let lim = if n < 1 { 1 } else { n }
        if total < lim {
          total
        } else {
          lim
        }
      }
      SelectMaxTagCount::Responsive => {
        if total == 0 {
          return 0
        }
        let avail_raw = trig_width_sig.get() - (76.0 : Float)
        let avail = if avail_raw < (72.0 : Float) {
          (72.0 : Float)
        } else {
          avail_raw
        }
        let mut used : Float = 0.0
        let mut count = 0
        for i in 0..<total {
          let tw = select_estimate_tag_width(arr[i].label, !eff_disabled) +
            (4.0 : Float)
          let reserve : Float = if i + 1 < total { (44.0 : Float) } else { 0.0 }
          if count == 0 || used + tw + reserve <= avail {
            used = used + tw
            count = count + 1
          } else {
            break
          }
        }
        count
      }
    }
  })

  let is_inline_tag_input = !show_menu && eff_filterable && eff_tag

  let placeholder_node = @ui_dsl.show(
    fn() { !is_inline_tag_input && resolved_selected_memo.get().is_empty() },
    fn() {
      let ph = @ui_dsl.text(
        placeholder,
        size=eff_size.font_size(t0),
        color=@ui_dsl.use_theme_peek().text_muted,
        overflow=@ui_protocol.TextOverflow::Ellipsis,
      )
      @ui_dsl.bind_text_style(ph, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: eff_size.font_size(t),
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      ph
    },
  )

  let render_default_tag = fn(opt : SelectOption) -> @ui_dsl.Node {
    let tag_val = opt.value
    let lbl = @ui_dsl.text(
      opt.label,
      size=12.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=@ui_dsl.use_theme_peek().text_primary,
      overflow=@ui_protocol.TextOverflow::Ellipsis,
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let pill_children : Array[@ui_dsl.Node] = [lbl]
    if !eff_disabled {
      let x_txt = @ui_dsl.text(
        "×",
        size=12.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_muted,
      )
      let x_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.pad_xy(2.0, 0.0),
        ]),
        test_id="\{base_tid}-tag-remove-\{tag_val}",
        children=[x_txt],
      )
      let x_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) {
          suppress_next_trigger_click.val = true
          remove_value(tag_val)
        }
      })
      @ui_protocol.emit_bind_event(
        x_btn.id(),
        @ui_protocol.EventKind::Click,
        x_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(x_hid) })
      pill_children.push(x_btn)
    }
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(7.0, 2.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.radius(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      ]),
      test_id="\{base_tid}-tag-\{tag_val}",
      children=pill_children,
    )
  }

  let visible_tags = @ui_dsl.for_each(
    fn() {
      let arr = resolved_selected_memo.get()
      let lim = visible_count_memo.get()
      let out : Array[SelectOption] = Array(capacity=lim)
      for i in 0..<lim {
        out.push(arr[i])
      }
      out
    },
    key=fn(opt) { opt.value },
    fn(opt) {
      match render_tag {
        Some(rt) =>
          rt(opt, fn() {
            suppress_next_trigger_click.val = true
            remove_value(opt.value)
          })
        None => render_default_tag(opt)
      }
    },
    direction=@ui_protocol.Direction::Row,
    flex_wrap=if eff_max_mode == SelectMaxTagCount::Responsive {
      @ui_protocol.FlexWrap::NoWrap
    } else {
      @ui_protocol.FlexWrap::Wrap
    },
    gap=4.0,
    cross_gap=4.0,
  )

  let overflow_badge = @ui_dsl.show(
    fn() { resolved_selected_memo.get().length() > visible_count_memo.get() },
    fn() {
      let ov_txt = @ui_dsl.text_dyn(
        fn() {
          let extra = resolved_selected_memo.get().length() -
            visible_count_memo.get()
          "+\{extra}"
        },
        size=11.5,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().accent_primary,
      )
      @ui_dsl.bind_text_style(ov_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 11.5,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.accent_primary,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let badge_pill = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(6.0, 2.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.bg_dyn(fn() {
            widget_color_alpha(@ui_dsl.use_theme().accent_primary, 0.14)
          }),
        ]),
        test_id="\{base_tid}-overflow",
        children=[ov_txt],
      )
      popover(
        trigger_mode=PopoverTrigger::Hover,
        placement=@ui_base.FloatingPlacement::Top,
        max_width=280.0,
        test_id="\{base_tid}-overflow-popover",
        trigger=fn() { badge_pill },
        content=fn() {
          @ui_dsl.for_each(
            fn() {
              let arr = resolved_selected_memo.get()
              let start = visible_count_memo.get()
              let out : Array[SelectOption] = []
              for i in start..<arr.length() {
                out.push(arr[i])
              }
              out
            },
            key=fn(opt) { opt.value },
            fn(opt) { render_default_tag(opt) },
            direction=@ui_protocol.Direction::Row,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            gap=4.0,
            cross_gap=4.0,
          )
        },
      )
    },
  )

  let left_children : Array[@ui_dsl.Node] = [
    placeholder_node, visible_tags, overflow_badge,
  ]
  if is_inline_tag_input {
    let inline_inp = text_input_impl(
      search_query,
      placeholder="",
      placeholder_dyn=fn() {
        if resolved_selected_memo.get().is_empty() {
          placeholder
        } else {
          ""
        }
      },
      disabled=eff_disabled,
      read_only=false,
      secret=false,
      size=select_control_size_to_input_size(eff_size),
      status_fn=fn() { InputStatus::Default },
      round=false,
      clearable=false,
      loading=false,
      show_count=false,
      width=@ui_protocol.Size::Fill,
      borderless=true,
      test_id="\{base_tid}-search",
      on_input=handle_search_input,
      on_focus=fn() {
        focused.set(true)
        if on_focus is Some(cb) {
          cb()
        }
      },
      on_blur=fn() {
        focused.set(false)
        if on_blur is Some(cb) {
          cb()
        }
      },
      on_key_down=fn(key_code, _mods) {
        if key_code == @ui_protocol.KEY_BACKSPACE &&
          search_query.peek().is_empty() {
          let cur = selected.peek()
          if !cur.is_empty() {
            remove_value(cur[cur.length() - 1])
            return true
          }
        }
        false
      },
      on_submit=fn(raw) { commit_inline_tag(raw) },
    )
    search_id_ref.val = Some(inline_inp.id())
    left_children.push(
      @ui_dsl.row(
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(80.0),
        align=@ui_protocol.Align::Center,
        children=[inline_inp],
      ),
    )
  }

  let clear_all_node = @ui_dsl.show(
    fn() {
      clearable && !eff_disabled && !resolved_selected_memo.get().is_empty()
    },
    fn() {
      let clr_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_muted,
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
          suppress_next_trigger_click.val = true
          do_clear_all()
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

  let suffix_indicator : @ui_dsl.Node = @ui_dsl.row(
    align=@ui_protocol.Align::Center,
    children=[
      @ui_dsl.show(is_loading, fn() { loading_arc_spinner(14.0, 1.8) }),
      @ui_dsl.show(fn() { !is_loading() && show_arrow }, fn() {
        match render_arrow {
          Some(ra) =>
            @ui_dsl.for_each(
              fn() { [open.get()] },
              key=fn(is_op) { if is_op { "open" } else { "closed" } },
              fn(is_op) { ra(is_op) },
            )
          None => {
            let chevron = @ui_dsl.text_dyn(
              fn() { if open.get() { "▴" } else { "▾" } },
              size=12.0,
              color=@ui_dsl.use_theme_peek().text_muted,
              align=@ui_protocol.TextAlign::Center,
            )
            @ui_dsl.bind_text_style(chevron, fn() {
              let t = @ui_dsl.use_theme()
              {
                font_size: 12.0,
                weight: @ui_protocol.FontWeight::Regular,
                color: t.text_muted,
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            chevron
          }
        }
      }),
    ],
  )

  let left_content = @ui_dsl.row(
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    flex_wrap=if eff_max_mode == SelectMaxTagCount::Responsive {
      @ui_protocol.FlexWrap::NoWrap
    } else {
      @ui_protocol.FlexWrap::Wrap
    },
    gap=4.0,
    cross_gap=4.0,
    align=@ui_protocol.Align::Center,
    children=left_children,
  )
  let right_controls = @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
    clear_all_node, suffix_indicator,
  ])

  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if eff_disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else if is_inline_tag_input {
          @ui_protocol.CursorIcon::Text
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    width=if fill_width {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(box_w)
    },
    min_height=@ui_protocol.Size::Px(eff_size.height(t0)),
    padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=10.0),
    gap=6.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=eff_size.radius(t0),
    border_width=1.0,
    border_color=t0.border,
    opacity?=if eff_disabled { Some((0.5 : Float)) } else { None },
    animate=fw_input_transition(),
    test_id="\{base_tid}-trigger",
    children=[left_content, right_controls],
  )
  trigger_id_ref.val = Some(trigger.id())

  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = !eff_disabled && open.get()
    let is_foc = !eff_disabled && focused.get()
    let is_active = is_open || is_foc
    let is_hov = !eff_disabled && hovered.get()
    let st = eff_status()
    let (bc, ring_c) = match st {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (
          if eff_disabled {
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
      opacity: Some(if eff_disabled { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if eff_disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else if is_inline_tag_input {
          @ui_protocol.CursorIcon::Text
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })

  if controller is Some(ctrl) {
    ctrl.focus_fn.val = fn() {
      if !eff_disabled {
        focused.set(true)
        if trigger_id_ref.val is Some(tid) {
          @ui_protocol.request_focus(tid)
        }
        if on_focus is Some(cb) {
          cb()
        }
        if show_on_focus {
          open_popup()
        }
      }
    }
    ctrl.blur_fn.val = fn() {
      focused.set(false)
      close_popup()
      if on_blur is Some(cb) {
        cb()
      }
    }
    ctrl.focus_input_fn.val = fn() {
      if !eff_disabled && eff_filterable {
        if search_id_ref.val is Some(sid) {
          @ui_protocol.request_focus(sid)
        } else if trigger_id_ref.val is Some(tid) {
          @ui_protocol.request_focus(tid)
        }
      }
    }
    ctrl.blur_input_fn.val = fn() {
      focused.set(false)
      if on_blur is Some(cb) {
        cb()
      }
    }
    ctrl.open_fn.val = open_popup
    ctrl.close_fn.val = close_popup
  }

  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let cur = resolved_selected_memo.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if eff_disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some(placeholder),
      value: Some("\{cur.length()} selected"),
      description: None,
      state_bits: Some(bits),
    })
  })

  let move_highlight = fn(delta : Int32) {
    let opts = rows_memo.peek().1
    let total = opts.length()
    if total <= 0 {
      return
    }
    let cur = highlight_idx.peek()
    let mut next = if cur < 0 {
      if delta > 0 {
        0
      } else {
        total - 1
      }
    } else {
      (cur + delta + total) % total
    }
    for _ in 0..<total {
      if !opts[next].disabled {
        highlight_idx.set(next)
        return
      }
      next = (next + delta + total) % total
    }
  }

  if !eff_disabled {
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
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if suppress_next_trigger_click.val {
            suppress_next_trigger_click.val = false
          } else if is_inline_tag_input {
            if search_id_ref.val is Some(sid) {
              @ui_protocol.request_focus(sid)
            }
          } else if open.peek() {
            close_popup()
          } else {
            open_popup()
          }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => {
          focused.set(is_foc)
          if is_foc {
            if on_focus is Some(cb) {
              cb()
            }
            if show_on_focus {
              open_popup()
            }
          } else if on_blur is Some(cb) {
            cb()
          }
        }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if keyboard {
            if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE {
              if !is_inline_tag_input {
                if open.peek() {
                  close_popup()
                } else {
                  open_popup()
                }
              }
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              close_popup()
            } else if key_code == @ui_protocol.KEY_BACKSPACE {
              let cur = selected.peek()
              if !cur.is_empty() {
                remove_value(cur[cur.length() - 1])
              }
            }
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

  let wrapper = @ui_dsl.column(
    width=if fill_width {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(box_w)
    },
    test_id?,
    children=[trigger],
  )
  if eff_max_mode == SelectMaxTagCount::Responsive {
    let w_hid = @ui_protocol.register_handler(fn(evt) {
      if evt is @ui_protocol.EventFrame::LayoutChanged(width=w, ..) {
        if w > (20.0 : Float) &&
          (w - trig_width_sig.peek()).abs() > (1.0 : Float) {
          trig_width_sig.set(w)
        }
      }
    })
    @ui_protocol.emit_bind_event(
      wrapper.id(),
      @ui_protocol.EventKind::LayoutChanged,
      w_hid,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.emit_bind_event(
        wrapper.id(),
        @ui_protocol.EventKind::LayoutChanged,
        @ui_protocol.HandlerId::new(0U),
      )
      @ui_protocol.unregister_handler(w_hid)
    })
  }

  let backdrop_layer = @ui_dsl.show(fn() { show_menu && open.get() }, fn() {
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
          close_popup()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => close_popup()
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
    fn() { show_menu && open.get() },
    exit_transition=fw_popup_exit_transition(),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      let trig_rect = @ui_dsl.use_node_rect(trigger)
      let panel_children : Array[@ui_dsl.Node] = []
      if header is Some(render_hdr) {
        panel_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0),
            align=@ui_protocol.Align::Center,
            children=[render_hdr()],
          ),
        )
        panel_children.push(divider())
      }
      if eff_filterable {
        let search_node = text_input_impl(
          search_query,
          placeholder=if eff_tag && !remote {
            "Search or create..."
          } else {
            "Search..."
          },
          disabled=false,
          read_only=false,
          secret=false,
          size=InputSize::Small,
          status_fn=fn() { InputStatus::Default },
          round=false,
          clearable=false,
          loading=false,
          show_count=false,
          width=@ui_protocol.Size::Fill,
          borderless=false,
          test_id="\{base_tid}-search",
          on_input=handle_search_input,
          on_key_down=fn(key_code, _mods) {
            if !keyboard {
              return false
            }
            if key_code == @ui_protocol.KEY_DOWN {
              move_highlight(1)
              true
            } else if key_code == @ui_protocol.KEY_UP {
              move_highlight(-1)
              true
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              close_popup()
              true
            } else {
              false
            }
          },
          on_submit=fn(raw) {
            let opts = rows_memo.peek().1
            let hi = highlight_idx.peek()
            if hi >= 0 && hi < opts.length() {
              let opt = opts[hi]
              let is_cr = match being_created.peek() {
                Some(bc) => bc.value == opt.value
                None => false
              }
              toggle_option(opt, is_cr)
            } else if eff_tag && !remote {
              commit_inline_tag(raw)
            }
          },
        )
        search_id_ref.val = Some(search_node.id())
        @ui_reactive.on_cleanup(fn() { search_id_ref.val = None })
        panel_children.push(search_node)
      }
      let body = select_render_menu_body(
        rows_memo,
        highlight_idx,
        fn(v) { selected.get().contains(v) },
        toggle_option,
        is_loading,
        eff_menu_size,
        consistent_menu_width,
        virtual_scroll,
        max_menu_height,
        show_checkmark,
        reset_menu_on_options_change,
        base_tid,
        render_label,
        render_group_label,
        render_option,
        render_option_wrapper,
        empty,
        on_scroll,
      )
      panel_children.push(body)
      if action is Some(render_act) {
        panel_children.push(divider())
        panel_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0),
            align=@ui_protocol.Align::Center,
            children=[render_act()],
          ),
        )
      }

      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=700,
        width=if consistent_menu_width {
          @ui_protocol.Size::Px(box_w)
        } else {
          @ui_protocol.Size::Auto
        },
        align=@ui_protocol.Align::Stretch,
        style=@ui_dsl.Style::of([
          @ui_dsl.min_width(@ui_protocol.Size::Px(box_w)),
          @ui_dsl.pad(6.0),
          @ui_dsl.gap(6.0),
          @ui_dsl.radius(8.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(fw_popup_shadow()),
        ]),
        test_id="\{base_tid}-menu",
        children=panel_children,
      )
      @ui_protocol.emit_set_semantics(panel.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(placeholder),
      })
      let esc_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) &&
          key_code == @ui_protocol.KEY_ESCAPE {
          close_popup()
        }
      })
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::Click,
        esc_hid,
      )
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::KeyDown,
        esc_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(esc_hid) })

      let panel_rect = @ui_dsl.use_node_rect(panel)
      let panel_size = @ui_reactive.use_memo(fn() {
        let pr = panel_rect.get()
        (pr.width, pr.height)
      })
      @ui_dsl.bind_layout_style(panel, fn() {
        let r = trig_rect.get()
        let (pr_w, pr_h) = panel_size.get()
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
        let anchor_w = if r.width > (1.0 : Float) { r.width } else { box_w }
        let est_h : Float = if pr_h > (8.0 : Float) {
          pr_h
        } else if eff_filterable {
          max_menu_height + (54.0 : Float)
        } else {
          max_menu_height + (16.0 : Float)
        }
        let float_w = if consistent_menu_width {
          anchor_w
        } else if pr_w > anchor_w {
          pr_w
        } else {
          anchor_w
        }
        let pos = @ui_base.compute_floating_position(
          anchor=r,
          floating_width=float_w,
          floating_height=est_h,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement~,
          offset=6.0,
        )
        if consistent_menu_width {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            left: Some(pos.x),
            top: Some(pos.y),
            width: Some(@ui_protocol.Size::Px(anchor_w)),
            min_width: Some(@ui_protocol.Size::Px(anchor_w)),
          }
        } else {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            left: Some(pos.x),
            top: Some(pos.y),
            width: Some(@ui_protocol.Size::Auto),
            min_width: Some(@ui_protocol.Size::Px(anchor_w)),
          }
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

  @ui_dsl.column(
    width=if fill_width {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(box_w)
    },
    gap=0.0,
    children=[wrapper, backdrop_layer, popover_layer],
  )
}
