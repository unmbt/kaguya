///|
/// Authentic `line-md:loading-twotone-loop` style animated SVG spinner
/// (faint full ring + spinning arc using `<animateTransform type="rotate" repeatCount="indefinite"/>`).
pub fn icon_line_md_loading_loop() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path stroke-opacity=\"0.25\" d=\"M12 3c4.97 0 9 4.03 9 9c0 4.97 -4.03 9 -9 9c-4.97 0 -9 -4.03 -9 -9c0 -4.97 4.03 -9 9 -9Z\"/><path stroke-dasharray=\"18 44\" d=\"M12 3c4.97 0 9 4.03 9 9c0 4.97 -4.03 9 -9 9c-4.97 0 -9 -4.03 -9 -9c0 -4.97 4.03 -9 9 -9Z\"><animateTransform attributeName=\"transform\" type=\"rotate\" from=\"0 12 12\" to=\"360 12 12\" dur=\"0.9s\" repeatCount=\"indefinite\"/></path></g></svg>"
}

///|
/// Authentic `line-md:confirm-circle` animated SVG: outer circle draws smoothly via
/// `stroke-dashoffset` (`0..0.45s`), followed by the inner checkmark stroke (`0.4s..0.72s`, `fill="freeze"`).
pub fn icon_line_md_confirm_circle() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path stroke-dasharray=\"64\" stroke-dashoffset=\"64\" d=\"M3 12c0 -4.97 4.03 -9 9 -9c4.97 0 9 4.03 9 9c0 4.97 -4.03 9 -9 9c-4.97 0 -9 -4.03 -9 -9Z\"><animate fill=\"freeze\" attributeName=\"stroke-dashoffset\" dur=\"0.48s\" values=\"64;0\" keySplines=\"0.4 0 0.2 1\"/></path><path stroke-dasharray=\"16\" stroke-dashoffset=\"16\" d=\"M8 12l3 3l5 -6\"><animate fill=\"freeze\" attributeName=\"stroke-dashoffset\" begin=\"0.42s\" dur=\"0.28s\" values=\"16;0\" keySplines=\"0.4 0 0.2 1\"/></path></g></svg>"
}

///|
/// Authentic `line-md:sunny-outline-loop` animated sun icon with slowly rotating rays.
pub fn icon_line_md_sun() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><circle cx=\"12\" cy=\"12\" r=\"4.5\"/><g><line x1=\"12\" y1=\"2.5\" x2=\"12\" y2=\"4.5\"/><line x1=\"12\" y1=\"19.5\" x2=\"12\" y2=\"21.5\"/><line x1=\"2.5\" y1=\"12\" x2=\"4.5\" y2=\"12\"/><line x1=\"19.5\" y1=\"12\" x2=\"21.5\" y2=\"12\"/><line x1=\"5.3\" y1=\"5.3\" x2=\"6.8\" y2=\"6.8\"/><line x1=\"17.2\" y1=\"17.2\" x2=\"18.7\" y2=\"18.7\"/><line x1=\"18.7\" y1=\"5.3\" x2=\"17.2\" y2=\"6.8\"/><line x1=\"6.8\" y1=\"17.2\" x2=\"5.3\" y2=\"18.7\"/><animateTransform attributeName=\"transform\" type=\"rotate\" from=\"0 12 12\" to=\"360 12 12\" dur=\"12s\" repeatCount=\"indefinite\"/></g></g></svg>"
}

///|
/// Authentic `line-md:moon-rising-loop` crescent moon icon with gentle stroke entrance and twinkling star.
pub fn icon_line_md_moon() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path stroke-dasharray=\"56\" stroke-dashoffset=\"56\" d=\"M12 3a7.5 7.5 0 0 0 9 9a9 9 0 1 1 -9 -9Z\"><animate fill=\"freeze\" attributeName=\"stroke-dashoffset\" dur=\"0.55s\" values=\"56;0\" keySplines=\"0.4 0 0.2 1\"/></path><path d=\"M17 4v4M15 6h4\" stroke-width=\"1.6\"><animate attributeName=\"opacity\" values=\"0.35;1;0.35\" dur=\"1.8s\" repeatCount=\"indefinite\"/></path></g></svg>"
}

///|
/// Authentic `line-md:bell-alert-loop` gently swinging notification bell.
pub fn icon_line_md_bell_alert() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><g><path d=\"M12 3a6 6 0 0 1 6 6v4l2 2H4l2 -2V9a6 6 0 0 1 6 -6Z\"/><path d=\"M10 19a2 2 0 0 0 4 0\"/><animateTransform attributeName=\"transform\" type=\"rotate\" values=\"0 12 4;14 12 4;-14 12 4;8 12 4;-8 12 4;0 12 4\" dur=\"1.4s\" repeatCount=\"indefinite\"/></g></g></svg>"
}

///|
/// Static Iconify (`lucide:sparkles`) vector icon using `currentColor`.
pub fn icon_iconify_sparkles() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path d=\"M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3Z\"/><path d=\"M19 3v3M17.5 4.5h3M5 17v3M3.5 18.5h3\"/></g></svg>"
}

///|
/// Static Iconify (`lucide:palette`) vector icon using `currentColor`.
pub fn icon_iconify_palette() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path d=\"M12 22a1 1 0 0 1 0 -20a10 9 0 0 1 10 9a5 5 0 0 1 -5 5h-2.25a1.75 1.75 0 0 0 -1.4 2.8l.3 .4a1.75 1.75 0 0 1 -1.4 2.8Z\"/><circle cx=\"13.5\" cy=\"6.5\" r=\"1\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"10.5\" r=\"1\" fill=\"currentColor\"/><circle cx=\"8.5\" cy=\"7.5\" r=\"1\" fill=\"currentColor\"/><circle cx=\"6.5\" cy=\"12.5\" r=\"1\" fill=\"currentColor\"/></g></svg>"
}

///|
/// Static Iconify (`lucide:sliders-horizontal`) vector icon using `currentColor`.
pub fn icon_iconify_sliders() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><line x1=\"3\" y1=\"6\" x2=\"21\" y2=\"6\"/><circle cx=\"9\" cy=\"6\" r=\"2.2\" fill=\"currentColor\"/><line x1=\"3\" y1=\"12\" x2=\"21\" y2=\"12\"/><circle cx=\"15\" cy=\"12\" r=\"2.2\" fill=\"currentColor\"/><line x1=\"3\" y1=\"18\" x2=\"21\" y2=\"18\"/><circle cx=\"10\" cy=\"18\" r=\"2.2\" fill=\"currentColor\"/></g></svg>"
}

///|
/// Static Iconify (`lucide:layers`) vector icon using `currentColor`.
pub fn icon_iconify_layers() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><polygon points=\"12 3 21 8 12 13 3 8 12 3\"/><polyline points=\"3 13 12 18 21 13\"/><polyline points=\"3 17 12 22 21 17\"/></g></svg>"
}

///|
/// Static Iconify (`lucide:rocket`) vector icon using `currentColor`.
pub fn icon_iconify_rocket() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><path d=\"M4.5 16.5c-1.5 1.26 -2 5 -2 5s3.74 -.5 5 -2c.71 -.84 .7 -2.13 -.09 -2.91a2.18 2.18 0 0 0 -2.91 -.09Z\"/><path d=\"M12 15l-3 -3a22 22 0 0 1 2 -3.95A12.88 12.88 0 0 1 22 2c0 2.72 -.78 7.5 -6 11a22.35 22.35 0 0 1 -4 2Z\"/><circle cx=\"15\" cy=\"9\" r=\"1.2\" fill=\"currentColor\"/></g></svg>"
}
