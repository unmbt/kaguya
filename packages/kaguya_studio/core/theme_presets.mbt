///|
/// Curated accent color presets inspired by Naive UI and modern desktop studios.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) enum StudioPreset {
  Emerald
  Ocean
  Violet
  Amber
}

///|
/// Return all supported accent presets in display order.
pub fn StudioPreset::all() -> Array[StudioPreset] {
  [Emerald, Ocean, Violet, Amber]
}

///|
/// Stable lowercase identifier for serialization, test IDs, and theme controls.
pub fn StudioPreset::id(self : StudioPreset) -> String {
  match self {
    Emerald => "emerald"
    Ocean => "ocean"
    Violet => "violet"
    Amber => "amber"
  }
}

///|
/// Localized human-readable preset name.
pub fn StudioPreset::label(self : StudioPreset, is_zh : Bool) -> String {
  match self {
    Emerald => if is_zh { "翡翠绿" } else { "Emerald" }
    Ocean => if is_zh { "晴海蓝" } else { "Ocean" }
    Violet => if is_zh { "星夜紫" } else { "Violet" }
    Amber => if is_zh { "琥珀金" } else { "Amber" }
  }
}

///|
/// Primary accent hex RGB value tuned for Dark or Light polarity.
pub fn StudioPreset::accent_hex(self : StudioPreset, dark : Bool) -> UInt32 {
  if dark {
    match self {
      Emerald => 0x63E2B7U
      Ocean => 0x70C0E8U
      Violet => 0xB794F4U
      Amber => 0xF2C97DU
    }
  } else {
    match self {
      Emerald => 0x18A058U
      Ocean => 0x2080F0U
      Violet => 0x7C3AEDU
      Amber => 0xD97706U
    }
  }
}

///|
fn preset_hover_hex(preset : StudioPreset, dark : Bool) -> UInt32 {
  if dark {
    match preset {
      Emerald => 0x7FE7C4U
      Ocean => 0x8ACBECU
      Violet => 0xC9B0F8U
      Amber => 0xF5D599U
    }
  } else {
    match preset {
      Emerald => 0x36AD6AU
      Ocean => 0x4098FCU
      Violet => 0x8B5CF6U
      Amber => 0xF59E0BU
    }
  }
}

///|
fn preset_pressed_hex(preset : StudioPreset, dark : Bool) -> UInt32 {
  if dark {
    match preset {
      Emerald => 0x5ACEA7U
      Ocean => 0x5AAFE0U
      Violet => 0x9F7AEAU
      Amber => 0xE6B65DU
    }
  } else {
    match preset {
      Emerald => 0x0C7A43U
      Ocean => 0x1060C9U
      Violet => 0x6D28D9U
      Amber => 0xB45309U
    }
  }
}

///|
fn preset_on_accent_dark(preset : StudioPreset) -> @ui_protocol.Color {
  match preset {
    Emerald => @ui_protocol.Color::hex(0x0B1512U)
    Ocean => @ui_protocol.Color::hex(0x09131AU)
    Violet => @ui_protocol.Color::hex(0x140D22U)
    Amber => @ui_protocol.Color::hex(0x1C1406U)
  }
}

///|
fn clamp_radius_scale(scale : Float) -> Float {
  let min_s : Float = 0.0
  let max_s : Float = 2.5
  if scale < min_s {
    min_s
  } else if scale > max_s {
    max_s
  } else {
    scale
  }
}

///|
/// Resolve concrete WCAG-AA compliant `ThemeTokens` from user theme preference,
/// host system dark flag, selected `StudioPreset`, and border radius scale factor.
pub fn resolve_studio_theme(
  pref : @ui_dsl.ThemePreference,
  system_dark : Bool,
  preset : StudioPreset,
  radius_scale : Float,
) -> @ui_dsl.ThemeTokens {
  let is_dark = match pref {
    System => system_dark
    Dark => true
    Light => false
  }
  let s = clamp_radius_scale(radius_scale)
  let r_sm : Float = (4.0 : Float) * s
  let r_md : Float = (8.0 : Float) * s
  let r_lg : Float = (12.0 : Float) * s
  let accent = @ui_protocol.Color::hex(preset.accent_hex(is_dark))
  let hover = @ui_protocol.Color::hex(preset_hover_hex(preset, is_dark))
  let pressed = @ui_protocol.Color::hex(preset_pressed_hex(preset, is_dark))
  if is_dark {
    let base = @ui_dsl.ThemeTokens::dark()
    {
      ..base,
      mode: @ui_dsl.ThemeMode::Dark,
      bg_canvas: @ui_protocol.Color::hex(0x101014U),
      bg_surface: @ui_protocol.Color::hex(0x18181CU),
      bg_surface_elevated: @ui_protocol.Color::hex(0x222228U),
      bg_surface_secondary: @ui_protocol.Color::hex(0x1E1E24U),
      bg_backdrop: @ui_protocol.Color::rgba(0, 0, 0, 0.65),
      border: @ui_protocol.Color::hex(0x32323CU),
      border_subtle: @ui_protocol.Color::hex(0x26262EU),
      border_strong: @ui_protocol.Color::hex(0x464654U),
      border_focus: accent,
      text_primary: @ui_protocol.Color::hex(0xF3F4F6U),
      text_secondary: @ui_protocol.Color::hex(0xA6AAB8U),
      text_muted: @ui_protocol.Color::hex(0x767B8AU),
      text_on_accent: preset_on_accent_dark(preset),
      accent_primary: accent,
      accent_hover: hover,
      accent_pressed: pressed,
      accent_suppl: hover,
      info: @ui_protocol.Color::hex(0x70C0E8U),
      info_hover: @ui_protocol.Color::hex(0x8ACBECU),
      info_pressed: @ui_protocol.Color::hex(0x5AAFE0U),
      info_suppl: @ui_protocol.Color::hex(0x3889C5U),
      success: @ui_protocol.Color::hex(0x63E2B7U),
      success_hover: @ui_protocol.Color::hex(0x7FE7C4U),
      success_pressed: @ui_protocol.Color::hex(0x5ACEA7U),
      success_suppl: @ui_protocol.Color::hex(0x2A947DU),
      warning: @ui_protocol.Color::hex(0xF2C97DU),
      warning_hover: @ui_protocol.Color::hex(0xF5D599U),
      warning_pressed: @ui_protocol.Color::hex(0xE6B65DU),
      warning_suppl: @ui_protocol.Color::hex(0xF08A00U),
      danger: @ui_protocol.Color::hex(0xE88080U),
      danger_hover: @ui_protocol.Color::hex(0xE98B8BU),
      danger_pressed: @ui_protocol.Color::hex(0xE57272U),
      danger_suppl: @ui_protocol.Color::hex(0xD03A52U),
      radius_sm: r_sm,
      radius_md: r_md,
      radius_lg: r_lg,
    }
  } else {
    let base = @ui_dsl.ThemeTokens::light()
    {
      ..base,
      mode: @ui_dsl.ThemeMode::Light,
      bg_canvas: @ui_protocol.Color::hex(0xFFFFFFU),
      bg_surface: @ui_protocol.Color::hex(0xF7F8FAU),
      bg_surface_elevated: @ui_protocol.Color::hex(0xFFFFFFU),
      bg_surface_secondary: @ui_protocol.Color::hex(0xEEF0F4U),
      bg_backdrop: @ui_protocol.Color::rgba(15, 23, 42, 0.45),
      border: @ui_protocol.Color::hex(0xE0E0E6U),
      border_subtle: @ui_protocol.Color::hex(0xEFEFF5U),
      border_strong: @ui_protocol.Color::hex(0xC2C6CEU),
      border_focus: accent,
      text_primary: @ui_protocol.Color::hex(0x1F2225U),
      text_secondary: @ui_protocol.Color::hex(0x525866U),
      text_muted: @ui_protocol.Color::hex(0x767C82U),
      text_on_accent: @ui_protocol.Color::hex(0xFFFFFFU),
      accent_primary: accent,
      accent_hover: hover,
      accent_pressed: pressed,
      accent_suppl: hover,
      info: @ui_protocol.Color::hex(0x2080F0U),
      info_hover: @ui_protocol.Color::hex(0x4098FCU),
      info_pressed: @ui_protocol.Color::hex(0x1060C9U),
      info_suppl: @ui_protocol.Color::hex(0x4098FCU),
      success: @ui_protocol.Color::hex(0x18A058U),
      success_hover: @ui_protocol.Color::hex(0x36AD6AU),
      success_pressed: @ui_protocol.Color::hex(0x0C7A43U),
      success_suppl: @ui_protocol.Color::hex(0x36AD6AU),
      warning: @ui_protocol.Color::hex(0xF0A020U),
      warning_hover: @ui_protocol.Color::hex(0xFCB040U),
      warning_pressed: @ui_protocol.Color::hex(0xC97C10U),
      warning_suppl: @ui_protocol.Color::hex(0xFCB040U),
      danger: @ui_protocol.Color::hex(0xD03050U),
      danger_hover: @ui_protocol.Color::hex(0xDE576DU),
      danger_pressed: @ui_protocol.Color::hex(0xAB1F3FU),
      danger_suppl: @ui_protocol.Color::hex(0xDE576DU),
      radius_sm: r_sm,
      radius_md: r_md,
      radius_lg: r_lg,
    }
  }
}
