///|
/// Dispatch one of the 9 General & Data Input component showcase pages by route slug.
/// Returns `Some((page_node, toc_anchors))` when `slug` belongs to this package.
pub fn render_general_input_component(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)])? {
  match slug {
    "button" => Some(render_button_page(ctx))
    "icon" => Some(render_icon_page(ctx))
    "badge-avatar" => Some(render_badge_avatar_page(ctx))
    "card-accordion" => Some(render_card_accordion_page(ctx))
    "kbd-divider" => Some(render_kbd_divider_page(ctx))
    "text-inputs" => Some(render_text_inputs_page(ctx))
    "selection-controls" => Some(render_selection_controls_page(ctx))
    "pickers-dropzone" => Some(render_pickers_dropzone_page(ctx))
    "form-validation" => Some(render_form_validation_page(ctx))
    _ => None
  }
}
