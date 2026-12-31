///|
priv struct StaticSvgCacheEntry {
  image_id : UInt32
  rgba : Bytes
}

///|
let static_svg_cache : Map[String, StaticSvgCacheEntry] = Map([])

///|
const MAX_STATIC_SVG_CACHE : Int32 = 512

///|
fn fnv1a_string(s : String) -> UInt32 {
  let mut h : UInt32 = 2166136261U
  for ch in s {
    let cp = ch.to_int().reinterpret_as_uint()
    h = (h ^ (cp & 0xFFU)) * 16777619U
    if cp > 0xFFU {
      h = (h ^ ((cp >> 8) & 0xFFU)) * 16777619U
    }
  }
  if h == 0U {
    1U
  } else {
    h
  }
}

///|
/// Clear the in-memory static Iconify SVG RGBA raster cache.
pub fn clear_static_svg_cache() -> Unit {
  static_svg_cache.clear()
}

///|
/// Current number of cached static SVG icon bitmaps.
pub fn static_svg_cache_size() -> Int32 {
  static_svg_cache.length()
}

///|
fn rasterize_static_svg_cached(
  doc : SvgDocument,
  markup_hash : UInt32,
  px_w : Int32,
  px_h : Int32,
  color : @ui_protocol.Color,
) -> (UInt32, Bytes) {
  let key = "\{markup_hash}:\{px_w}x\{px_h}:\{color.to_rgba_u32()}"
  match static_svg_cache.get(key) {
    Some(hit) => (hit.image_id, hit.rgba)
    None => {
      let rgba = doc.render_rgba(px_w, px_h, time_ms=0.0, current_color=color)
      // Reserve bit 31 (`0x80000000U`) for dynamic custom-animator IDs.
      let raw_id = fnv1a_string(key) & 0x7FFFFFFFU
      let image_id = if raw_id == 0U { 1U } else { raw_id }
      if static_svg_cache.length() >= MAX_STATIC_SVG_CACHE {
        static_svg_cache.clear()
      }
      static_svg_cache[key] = { image_id, rgba, }
      (image_id, rgba)
    }
  }
}

///|
/// Declarative Iconify / static or SMIL-animated SVG icon primitive.
/// - Static SVGs are cached by `(svg_hash, size, color)` and rendered via `NodeKind::Image`
///   into the GPU RGBA8 atlas (**0 steady-state GPU uploads**).
/// - Animated `line-md` SVGs automatically attach to the 120Hz render-thread custom animator
///   (**0 JS/reactive callbacks per frame**, in-place GPU atlas overwrite with 0 atlas growth).
/// - When `color` is `None` and `follow_theme=true`, `currentColor` reactively follows
///   `@ui_dsl.use_theme().text_primary` with **0 relayout** on Light/Dark switches.
pub fn svg_icon(
  markup : String,
  size~ : Float = 24.0,
  width? : Float,
  height? : Float,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  follow_theme~ : Bool = true,
  label? : String,
  test_id? : String,
) -> @ui_dsl.Node {
  let doc = SvgDocument::parse(markup)
  let w_dip = match width {
    Some(w) if w > (0.0 : Float) => w
    _ => if size > (0.0 : Float) { size } else { (24.0 : Float) }
  }
  let h_dip = match height {
    Some(h) if h > (0.0 : Float) => h
    _ => if size > (0.0 : Float) { size } else { (24.0 : Float) }
  }
  if doc.is_animated() {
    return svg_animated_doc(
      doc,
      w_dip,
      h_dip,
      color~,
      color_fn~,
      follow_theme~,
      playing=None,
      replay_trigger=None,
      speed=1.0,
      loop_override=None,
      label~,
      test_id~,
    )
  }
  // Supersample 2x for sharp icon edges on both 1x and HiDPI screens.
  let px_w = {
    let v = (w_dip * (2.0 : Float) + (0.5 : Float)).to_int()
    if v < 8 {
      8
    } else if v > 512 {
      512
    } else {
      v
    }
  }
  let px_h = {
    let v = (h_dip * (2.0 : Float) + (0.5 : Float)).to_int()
    if v < 8 {
      8
    } else if v > 512 {
      512
    } else {
      v
    }
  }
  let mhash = fnv1a_string(markup)
  let initial_color = match color {
    Some(c) => c
    None =>
      match color_fn {
        Some(f) => f(@ui_dsl.use_theme_peek())
        None =>
          if follow_theme {
            @ui_dsl.use_theme_peek().text_primary
          } else {
            @ui_protocol.Color::hex(0x0F172AU)
          }
      }
  }
  let (img_id, rgba) = rasterize_static_svg_cached(
    doc, mhash, px_w, px_h, initial_color,
  )
  let node = @ui_dsl.image_rgba(
    rgba,
    img_width=px_w,
    img_height=px_h,
    image_id=img_id,
    width=@ui_protocol.Size::Px(w_dip),
    height=@ui_protocol.Size::Px(h_dip),
    test_id?,
  )
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(node.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }
  if color is None && (color_fn is Some(_) || follow_theme) {
    let last_color = Ref(initial_color)
    let captured_theme = @ui_dsl.use_theme_signal()
    let _ = @ui_reactive.use_effect(fn() {
      let next_theme = match captured_theme {
        Some(sig) => sig.get()
        None => @ui_dsl.use_theme()
      }
      let next_c = match color_fn {
        Some(f) => f(next_theme)
        None => next_theme.text_primary
      }
      if next_c != last_color.val {
        last_color.val = next_c
        let (nid, nrgba) = rasterize_static_svg_cached(
          doc, mhash, px_w, px_h, next_c,
        )
        @ui_protocol.emit_set_image(node.id(), nid, px_w, px_h, nrgba)
      }
    })
  }
  node
}

///|
/// Declarative `line-md` / SMIL animated SVG widget stepped on the 120Hz render thread
/// with **0 reactive/JS callbacks per frame**, optional reactive `playing` / `replay_trigger`,
/// reactive `currentColor` theme binding, and deterministic virtual-clock stepping.
pub fn svg_animated(
  markup : String,
  size~ : Float = 24.0,
  width? : Float,
  height? : Float,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  follow_theme~ : Bool = true,
  playing? : @ui_reactive.Signal[Bool],
  replay_trigger? : @ui_reactive.Signal[Int32],
  speed~ : Double = 1.0,
  loop_override? : Bool,
  label? : String,
  test_id? : String,
) -> @ui_dsl.Node {
  let doc = SvgDocument::parse(markup)
  let w_dip = match width {
    Some(w) if w > (0.0 : Float) => w
    _ => if size > (0.0 : Float) { size } else { (24.0 : Float) }
  }
  let h_dip = match height {
    Some(h) if h > (0.0 : Float) => h
    _ => if size > (0.0 : Float) { size } else { (24.0 : Float) }
  }
  svg_animated_doc(
    doc,
    w_dip,
    h_dip,
    color~,
    color_fn~,
    follow_theme~,
    playing~,
    replay_trigger~,
    speed~,
    loop_override~,
    label~,
    test_id~,
  )
}

///|
fn svg_animated_doc(
  doc : SvgDocument,
  w_dip : Float,
  h_dip : Float,
  color~ : @ui_protocol.Color?,
  color_fn~ : ((@ui_dsl.ThemeTokens) -> @ui_protocol.Color)?,
  follow_theme~ : Bool,
  playing~ : @ui_reactive.Signal[Bool]?,
  replay_trigger~ : @ui_reactive.Signal[Int32]?,
  speed~ : Double,
  loop_override~ : Bool?,
  label~ : String?,
  test_id~ : String?,
) -> @ui_dsl.Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Custom)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Px(w_dip)),
    height: Some(@ui_protocol.Size::Px(h_dip)),
  })
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(id, {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }

  let initial_color = match color {
    Some(c) => c
    None =>
      match color_fn {
        Some(f) => f(@ui_dsl.use_theme_peek())
        None =>
          if follow_theme {
            @ui_dsl.use_theme_peek().text_primary
          } else {
            @ui_protocol.Color::hex(0x0F172AU)
          }
      }
  }
  let color_ref = Ref(initial_color)
  let playing_ref = Ref(
    match playing {
      Some(s) => s.peek()
      None => true
    },
  )
  let elapsed_ms = Ref(0.0)
  let rev_counter : Ref[UInt32] = Ref(1U)
  let dyn_image_id : UInt32 = 0x80000000U | (id.value & 0x7FFFFFFFU)
  let loops = match loop_override {
    Some(l) => l
    None => doc.is_indefinite()
  }
  let fin_dur = doc.duration_ms()
  let eff_speed = if speed <= 0.01 { 0.01 } else { speed }

  let px_w = {
    let v = (w_dip * (2.0 : Float) + (0.5 : Float)).to_int()
    if v < 8 {
      8
    } else if v > 512 {
      512
    } else {
      v
    }
  }
  let px_h = {
    let v = (h_dip * (2.0 : Float) + (0.5 : Float)).to_int()
    if v < 8 {
      8
    } else if v > 512 {
      512
    } else {
      v
    }
  }
  let surface = VectorCanvas::new(px_w, px_h)

  // Emit initial frame at t=0 so static dumps/initial layout have immediate valid pixels.
  doc.render_to_canvas(surface, time_ms=0.0, current_color=color_ref.val)
  @ui_protocol.emit_set_image(
    id,
    dyn_image_id,
    px_w,
    px_h,
    surface.to_rgba_bytes(),
  )

  @engine_core.register_custom_animator(id, fn(dt_ms, _pw, _ph) {
    if playing_ref.val && dt_ms > 0.0 {
      elapsed_ms.val = elapsed_ms.val + dt_ms * eff_speed
      if loops && fin_dur > 1.0 && !doc.is_indefinite() {
        elapsed_ms.val = elapsed_ms.val % fin_dur
      }
    }
    doc.render_to_canvas(
      surface,
      time_ms=elapsed_ms.val,
      current_color=color_ref.val,
    )
    let r = rev_counter.val
    rev_counter.val = r + 1U
    let still_active = playing_ref.val &&
      (loops || (doc.is_animated() && elapsed_ms.val < fin_dur))
    Some({
      image_id: dyn_image_id,
      revision: r,
      width: px_w,
      height: px_h,
      rgba: surface.to_rgba_bytes(),
      still_active,
    })
  })

  // Optional reactive hooks (zero per-frame runs — fire ONLY when theme/playing/replay changes).
  if color is None && (color_fn is Some(_) || follow_theme) {
    let captured_theme = @ui_dsl.use_theme_signal()
    let _ = @ui_reactive.use_effect(fn() {
      let next_theme = match captured_theme {
        Some(sig) => sig.get()
        None => @ui_dsl.use_theme()
      }
      let next_c = match color_fn {
        Some(f) => f(next_theme)
        None => next_theme.text_primary
      }
      if next_c != color_ref.val {
        color_ref.val = next_c
        @engine_core.wake_custom_animator(id)
      }
    })
  }
  if playing is Some(play_sig) {
    let _ = @ui_reactive.use_effect(fn() {
      let p = play_sig.get()
      if p != playing_ref.val {
        playing_ref.val = p
        @engine_core.wake_custom_animator(id)
      }
    })
  }
  if replay_trigger is Some(rep_sig) {
    let last_rep = Ref(rep_sig.peek())
    let _ = @ui_reactive.use_effect(fn() {
      let v = rep_sig.get()
      if v != last_rep.val {
        last_rep.val = v
        elapsed_ms.val = 0.0
        @engine_core.wake_custom_animator(id)
      }
    })
  }
  @ui_reactive.on_cleanup(fn() { @engine_core.unregister_custom_animator(id) })
  // Construct Node handle via existing DSL box/image pattern: return Node via id helper.
  @ui_dsl.node_from_id(id)
}

///|
/// Declarative custom 2D vector `canvas(...)` primitive backed by `NodeKind::Custom`.
/// - `draw(surface, elapsed_ms) -> Bool`: draws anti-aliased paths/fills/strokes/gradients onto
///   `surface` and returns `true` to keep animating on the 120Hz render thread or `false` to settle.
/// - When `animate=false` (default), `draw` executes once and re-runs cleanly whenever any `Signal`
///   read inside `redraw_on` (or `draw`) changes, updating the GPU RGBA8 atlas slot in-place.
pub fn canvas(
  width~ : Float,
  height~ : Float,
  draw : (VectorCanvas, Double) -> Bool,
  animate~ : Bool = false,
  radius~ : Float = 0.0,
  label? : String,
  test_id? : String,
) -> @ui_dsl.Node {
  let w_dip = if width < (1.0 : Float) { (1.0 : Float) } else { width }
  let h_dip = if height < (1.0 : Float) { (1.0 : Float) } else { height }
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Custom)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Px(w_dip)),
    height: Some(@ui_protocol.Size::Px(h_dip)),
  })
  if radius > (0.0 : Float) {
    @ui_protocol.emit_set_visual(id, {
      ..@ui_protocol.VisualStyle::empty(),
      radius: Some(radius),
    })
  }
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(id, {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }
  let px_w = {
    let v = (w_dip + (0.5 : Float)).to_int()
    if v < 1 {
      1
    } else if v > 1024 {
      1024
    } else {
      v
    }
  }
  let px_h = {
    let v = (h_dip + (0.5 : Float)).to_int()
    if v < 1 {
      1
    } else if v > 1024 {
      1024
    } else {
      v
    }
  }
  let dyn_image_id : UInt32 = 0x80000000U | (id.value & 0x7FFFFFFFU)
  let surface = VectorCanvas::new(px_w, px_h)
  if animate {
    let elapsed = Ref(0.0)
    let rev : Ref[UInt32] = Ref(1U)
    surface.clear()
    let _ = draw(surface, 0.0)
    @ui_protocol.emit_set_image(
      id,
      dyn_image_id,
      px_w,
      px_h,
      surface.to_rgba_bytes(),
    )
    @engine_core.register_custom_animator(id, fn(dt_ms, _pw, _ph) {
      if dt_ms > 0.0 {
        elapsed.val = elapsed.val + dt_ms
      }
      surface.clear()
      let keep = draw(surface, elapsed.val)
      let r = rev.val
      rev.val = r + 1U
      Some({
        image_id: dyn_image_id,
        revision: r,
        width: px_w,
        height: px_h,
        rgba: surface.to_rgba_bytes(),
        still_active: keep,
      })
    })
    @ui_reactive.on_cleanup(fn() { @engine_core.unregister_custom_animator(id) })
  } else {
    let captured_theme = @ui_dsl.use_theme_signal()
    let _ = @ui_reactive.use_effect(fn() {
      surface.clear()
      let _ = match captured_theme {
        Some(_) =>
          @ui_reactive.provide(@ui_dsl.theme_context(), captured_theme, fn() {
            draw(surface, 0.0)
          })
        None => draw(surface, 0.0)
      }
      @ui_protocol.emit_set_image(
        id,
        dyn_image_id,
        px_w,
        px_h,
        surface.to_rgba_bytes(),
      )
    })
  }
  @ui_dsl.node_from_id(id)
}
