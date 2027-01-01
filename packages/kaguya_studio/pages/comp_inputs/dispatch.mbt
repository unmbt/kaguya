///|
/// Dispatch one of the 24 dedicated General & Data Input component showcase pages by route slug.
/// Also supports legacy multi-component slug aliases for backwards compatibility.
/// Returns `Some((page_node, toc_anchors))` when `slug` belongs to this package.
pub fn render_general_input_component(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)])? {
  match slug {
    // General (8 dedicated pages)
    "button" => Some(render_button_page(ctx))
    "icon" => Some(render_icon_page(ctx))
    "badge" => Some(render_badge_page(ctx))
    "avatar" => Some(render_avatar_page(ctx))
    "card" => Some(render_card_page(ctx))
    "collapse" => Some(render_collapse_page(ctx))
    "kbd" => Some(render_kbd_page(ctx))
    "divider" => Some(render_divider_page(ctx))
    // Data Input (16 dedicated pages)
    "input" => Some(render_input_page(ctx))
    "textarea" => Some(render_textarea_page(ctx))
    "input-number" => Some(render_input_number_page(ctx))
    "checkbox" => Some(render_checkbox_page(ctx))
    "switch" => Some(render_switch_page(ctx))
    "radio" => Some(render_radio_page(ctx))
    "slider" => Some(render_slider_page(ctx))
    "select" => Some(render_select_page(ctx))
    "multi-select" => Some(render_multi_select_page(ctx))
    "cascader" => Some(render_cascader_page(ctx))
    "tree-select" => Some(render_tree_select_page(ctx))
    "date-picker" => Some(render_date_picker_page(ctx))
    "color-picker" => Some(render_color_picker_page(ctx))
    "rate" => Some(render_rate_page(ctx))
    "upload" => Some(render_upload_page(ctx))
    "input-otp" => Some(render_input_otp_page(ctx))
    "form" => Some(render_form_page(ctx))
    // Legacy multi-component slug aliases
    "badge-avatar" => Some(render_badge_page(ctx))
    "card-accordion" => Some(render_collapse_page(ctx))
    "kbd-divider" => Some(render_kbd_page(ctx))
    "text-inputs" => Some(render_input_page(ctx))
    "selection-controls" => Some(render_select_page(ctx))
    "pickers-dropzone" => Some(render_upload_page(ctx))
    "form-validation" => Some(render_form_page(ctx))
    _ => None
  }
}
