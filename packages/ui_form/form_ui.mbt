///|
/// Visual `Form` & `FormItem` layout and validation feedback widgets built on
/// `FormController` / `FormField[T]` and `@ui_dsl.FormControlContext`.

///|
/// Placement of field labels relative to the input control inside `form` / `form_item`.
#derive(Eq, Debug)
pub(all) enum FormLabelPlacement {
  Top
  Left
}

///|
priv struct FormLayoutConfig {
  size : @ui_dsl.ControlSize
  disabled : Bool
  label_placement : FormLabelPlacement
  label_width : Float
  inline : Bool
}

///|
let form_layout_ctx : @ui_reactive.Context[FormLayoutConfig?] = @ui_reactive.create_context(
  None,
)

///|
/// Visual form container backed by a `FormController` that propagates `size`, `disabled`,
/// `label_placement` (`Top` / `Left`), `label_width`, and `inline` layout down to all
/// descendant `form_item` and input controls via reactive Context.
pub fn form(
  controller : FormController,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  disabled~ : Bool = false,
  label_placement~ : FormLabelPlacement = FormLabelPlacement::Top,
  label_width~ : Float = 100.0,
  inline~ : Bool = false,
  gap~ : Float = 14.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  test_id? : String,
  children~ : () -> Array[@ui_dsl.Node],
) -> @ui_dsl.Node {
  let _ = controller
  let cfg : FormLayoutConfig = {
    size,
    disabled,
    label_placement,
    label_width,
    inline,
  }
  let ctrl_ctx : @ui_dsl.FormControlContext = {
    size,
    disabled,
    status: fn() { @ui_dsl.FormStatus::Default },
  }
  @ui_reactive.provide(form_layout_ctx, Some(cfg), fn() {
    @ui_dsl.provide_form_control_context(ctrl_ctx, fn() {
      let nodes = children()
      if inline {
        @ui_dsl.wrap(width~, gap~, cross_gap=gap, test_id?, children=nodes)
      } else {
        @ui_dsl.column(width~, gap~, test_id?, children=nodes)
      }
    })
  })
}

///|
/// Visual form item row wrapping a single labeled control with required `*` marker,
/// automatic `FormField[T]` error & async `validating` feedback animation,
/// `FormField::bind_node` A11y/focus wiring, and inherited `FormControlContext`.
pub fn[T] form_item(
  label~ : String,
  field? : FormField[T],
  required~ : Bool = false,
  label_placement? : FormLabelPlacement,
  label_width? : Float,
  size? : @ui_dsl.ControlSize,
  disabled? : Bool,
  validation_status? : () -> @ui_dsl.FormStatus,
  feedback? : () -> String?,
  validating? : () -> Bool,
  show_feedback~ : Bool = true,
  validate_on_blur~ : Bool = true,
  test_id? : String,
  children~ : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let parent_cfg = @ui_reactive.use_context(form_layout_ctx)
  let eff_size = match size {
    Some(s) => s
    None =>
      match parent_cfg {
        Some(c) => c.size
        None => @ui_dsl.ControlSize::Medium
      }
  }
  let eff_disabled = match disabled {
    Some(d) => d
    None =>
      match parent_cfg {
        Some(c) => c.disabled
        None => false
      }
  }
  let eff_placement = match label_placement {
    Some(p) => p
    None =>
      match parent_cfg {
        Some(c) => c.label_placement
        None => FormLabelPlacement::Top
      }
  }
  let eff_label_w = match label_width {
    Some(w) => w
    None =>
      match parent_cfg {
        Some(c) => c.label_width
        None => (100.0 : Float)
      }
  }
  let eff_inline = match parent_cfg {
    Some(c) => c.inline
    None => false
  }
  let get_error = fn() -> String? {
    match field {
      Some(f) => f.error.get()
      None =>
        match feedback {
          Some(fb) => fb()
          None => None
        }
    }
  }
  let get_validating = fn() -> Bool {
    match field {
      Some(f) => f.validating.get()
      None =>
        match validating {
          Some(v) => v()
          None => false
        }
    }
  }
  let get_status = fn() -> @ui_dsl.FormStatus {
    match get_error() {
      Some(_) => @ui_dsl.FormStatus::Error
      None =>
        match validation_status {
          Some(f) => f()
          None => @ui_dsl.FormStatus::Default
        }
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let lbl_children : Array[@ui_dsl.Node] = []
  if required {
    let star = @ui_dsl.text(
      "*",
      size=t0.font_sm,
      weight=@ui_protocol.FontWeight::Bold,
      color=t0.danger,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(star, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: t.font_sm,
        weight: @ui_protocol.FontWeight::Bold,
        color: t.danger,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    lbl_children.push(star)
  }
  let lbl_text = @ui_dsl.text(
    label,
    size=t0.font_sm,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_primary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(lbl_text, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: t.font_sm,
      weight: @ui_protocol.FontWeight::Medium,
      color: if eff_disabled {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  lbl_children.push(lbl_text)

  let label_row = match eff_placement {
    Left =>
      @ui_dsl.row(
        width=@ui_protocol.Size::Px(eff_label_w),
        height=@ui_protocol.Size::Px(eff_size.height(t0)),
        flex_shrink=0.0,
        gap=3.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::End,
        children=lbl_children,
      )
    Top =>
      @ui_dsl.row(
        gap=3.0,
        align=@ui_protocol.Align::Center,
        children=lbl_children,
      )
  }

  let ctrl_ctx : @ui_dsl.FormControlContext = {
    size: eff_size,
    disabled: eff_disabled,
    status: get_status,
  }
  let control_node = @ui_dsl.provide_form_control_context(ctrl_ctx, fn() {
    let child = children()
    match field {
      Some(f) => f.bind_node(child, validate_on_blur~)
      None => child
    }
  })

  let fb_tid = match test_id {
    Some(tid) => Some("\{tid}-feedback")
    None => None
  }
  let feedback_node = if show_feedback {
    @ui_dsl.show(
      fn() { get_error() is Some(_) || get_validating() },
      exit_transition=@ui_dsl.motion_height_expand(),
      exit_opacity=0.0,
      exit_ty=-3.0,
      fn() {
        let msg_node = @ui_dsl.text_dyn(
          fn() {
            if get_validating() {
              "Validating..."
            } else {
              match get_error() {
                Some(err) => err
                None => ""
              }
            }
          },
          size=t0.font_xs,
          color=t0.danger,
        )
        @ui_dsl.bind_text_style(msg_node, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: t.font_xs,
            weight: @ui_protocol.FontWeight::Regular,
            color: if get_validating() {
              t.info
            } else {
              t.danger
            },
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let row = @ui_dsl.row(
          padding=@ui_protocol.Edge::only(top=3.0),
          align=@ui_protocol.Align::Center,
          test_id?=fb_tid,
          children=[msg_node],
        )
        @ui_dsl.animate_enter(
          row,
          from_opacity=0.0,
          from_ty=-3.0,
          transition=@ui_dsl.motion_fade_down(),
        )
        row
      },
    )
  } else {
    @ui_dsl.column(children=[])
  }

  let control_col = @ui_dsl.column(
    flex_grow=if eff_inline { (0.0 : Float) } else { (1.0 : Float) },
    min_width=@ui_protocol.Size::Px(0.0),
    width=if eff_inline {
      @ui_protocol.Size::Auto
    } else {
      @ui_protocol.Size::Fill
    },
    gap=2.0,
    children=[control_node, feedback_node],
  )

  match eff_placement {
    Left =>
      @ui_dsl.row(
        width=if eff_inline {
          @ui_protocol.Size::Auto
        } else {
          @ui_protocol.Size::Fill
        },
        gap=12.0,
        align=@ui_protocol.Align::Start,
        test_id?,
        children=[label_row, control_col],
      )
    Top =>
      @ui_dsl.column(
        width=if eff_inline {
          @ui_protocol.Size::Auto
        } else {
          @ui_protocol.Size::Fill
        },
        gap=5.0,
        test_id?,
        children=[label_row, control_col],
      )
  }
}

///|
/// Non-generic convenience wrapper around `form_item` for custom validation closures
/// without a typed `FormField[T]`.
pub fn form_item_custom(
  label~ : String,
  required~ : Bool = false,
  label_placement? : FormLabelPlacement,
  label_width? : Float,
  size? : @ui_dsl.ControlSize,
  disabled? : Bool,
  validation_status? : () -> @ui_dsl.FormStatus,
  feedback? : () -> String?,
  validating? : () -> Bool,
  show_feedback~ : Bool = true,
  test_id? : String,
  children~ : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let no_field : FormField[String]? = None
  form_item(
    label~,
    field?=no_field,
    required~,
    label_placement?,
    label_width?,
    size?,
    disabled?,
    validation_status?,
    feedback?,
    validating?,
    show_feedback~,
    test_id?,
    children~,
  )
}
