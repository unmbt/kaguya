///|
fn count_non_transparent_pixels(rgba : Bytes) -> Int32 {
  let mut count = 0
  let n = rgba.length() / 4
  for i in 0..<n {
    if rgba[i * 4 + 3].to_int() > 16 {
      count = count + 1
    }
  }
  count
}

///|
test "parse_svg_path_d handles compact Iconify arc flags and all curve commands" {
  // Compact SVGO/Iconify syntax: `a2 2 0 012 2` (no space between `0` and `1` flags), negative signs without space.
  let p = @ui_svg.parse_svg_path_d(
    "M4 12a8 8 0 0116 0c0 4.4-3.6 8-8 8S4 16.4 4 12z M8 12q4-4 8 0t-8 0",
  )
  assert_eq(p.subpaths().length(), 2)
  assert_true(p.total_length() > 40.0)
}

///|
test "line-md confirm-circle SMIL stroke-dashoffset animates monotonically to freeze with 0 reactive callbacks" {
  @engine_core.clear_custom_animators()
  @ui_svg.clear_static_svg_cache()
  let engine = @engine_core.HeadlessApp::new(width=120, height=120)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      let node = @ui_svg.svg_icon(
        @ui_svg.icon_line_md_confirm_circle(),
        size=48.0,
        test_id="confirm-icon",
      )
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        children=[node],
      )
    })
  })

  // Advance initial frame at t=0ms (stroke-dashoffset=64 -> almost empty)
  engine.advance(ms=0.0)
  let fb0 = engine.render_framebuffer(bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0))
  let before_effects = @ui_reactive.effect_run_count()

  // Step 30 frames (250ms) at 120Hz -> circle halfway drawn; 0 reactive/JS callbacks!
  for _ in 0..<30 {
    engine.advance(ms=8.333)
  }
  let fb_mid = engine.render_framebuffer(
    bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
  )
  assert_eq(@ui_reactive.effect_run_count(), before_effects)
  assert_true(
    @engine_core.diff_framebuffer(fb0, fb_mid, tolerance=2).different_pixels >
    40,
  )

  // Step to completion (total > 750ms) -> finite line-md animation freezes and settles!
  let frames = engine.settle(max_frames=120, step_ms=8.333)
  assert_true(frames > 0 && frames < 120)
  assert_eq(@ui_reactive.effect_run_count(), before_effects)
  assert_eq(engine.arena().active_animation_count(), 0)
  let fb_end = engine.render_framebuffer(
    bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
  )
  assert_true(
    @engine_core.diff_framebuffer(fb_mid, fb_end, tolerance=2).different_pixels >
    40,
  )

  // Verify deterministic keyframe rendering matches byte-for-byte.
  let doc = @ui_svg.SvgDocument::parse(@ui_svg.icon_line_md_confirm_circle())
  let r1 = doc.render_rgba(48, 48, time_ms=300.0)
  let r2 = doc.render_rgba(48, 48, time_ms=300.0)
  assert_eq(r1, r2)
  assert_true(count_non_transparent_pixels(r1) > 80)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}

///|
test "static Iconify icon has 0 steady-state GPU uploads and 0 relayouts on currentColor theme switch" {
  @engine_core.clear_custom_animators()
  @ui_svg.clear_static_svg_cache()
  let engine = @engine_core.HeadlessApp::new(width=200, height=100)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_dsl.row(gap=8.0, children=[
        @ui_svg.svg_icon(
          @ui_svg.icon_iconify_sparkles(),
          size=32.0,
          test_id="sparkles",
        ),
        @ui_svg.svg_icon(
          @ui_svg.icon_iconify_palette(),
          size=32.0,
          test_id="palette",
        ),
      ])
    })
  })
  engine.advance(ms=16.0)
  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops1 = engine.build_display_list()
  let b1 = compiler.compile(200, 100, ops1)
  assert_eq(b1.rgba_atlas_uploads.length(), 2)
  let b2 = compiler.compile(200, 100, ops1)
  // Steady-state static Iconify icons: 0 GPU uploads!
  assert_eq(b2.rgba_atlas_uploads.length(), 0)

  // Toggle theme Light -> Dark: currentColor re-tints icons with 0 relayouts!
  theme.set(@ui_dsl.ThemeTokens::dark())
  engine.advance(ms=16.0)
  assert_eq(engine.stats().nodes_laid_out, 0)
  let fb_dark = engine.render_framebuffer(bg=@ui_protocol.Color::hex(0x0B1120U))
  let ops_dark = engine.build_display_list()
  let b_dark = compiler.compile(200, 100, ops_dark)
  assert_eq(b_dark.rgba_atlas_uploads.length(), 2)
  let b_dark2 = compiler.compile(200, 100, ops_dark)
  assert_eq(b_dark2.rgba_atlas_uploads.length(), 0)
  assert_true(fb_dark.width() == 200)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "animated SVG spinner reuses GPU RGBA8 atlas slot in-place with zero atlas growth" {
  @engine_core.clear_custom_animators()
  let engine = @engine_core.HeadlessApp::new(width=100, height=100)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(children=[
      @ui_svg.svg_animated(
        @ui_svg.icon_line_md_loading_loop(),
        size=36.0,
        test_id="spin",
      ),
    ])
  })
  let compiler = @engine_core.GpuSceneCompiler::new()
  engine.advance(ms=16.0)
  let b0 = compiler.compile(100, 100, engine.build_display_list())
  assert_eq(b0.rgba_atlas_image_count, 1)
  for _ in 0..<25 {
    engine.advance(ms=16.666)
    let b = compiler.compile(100, 100, engine.build_display_list())
    // Still 1 slot in atlas (in-place overwrite, zero atlas growth/eviction!).
    assert_eq(b.rgba_atlas_image_count, 1)
    assert_eq(b.rgba_atlas_uploads.length(), 1)
  }
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}

///|
test "custom vector canvas supports gradients, paths, and reactive redraws" {
  let level = @ui_reactive.use_signal(0.35)
  let engine = @engine_core.HeadlessApp::new(width=160, height=80)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(children=[
      @ui_svg.canvas(
        width=140.0,
        height=60.0,
        radius=8.0,
        test_id="wave-canvas",
        fn(c, _t) {
          let lv = level.get()
          let grad = @ui_svg.VectorPaint::LinearGradient(
            x0=0.0,
            y0=0.0,
            x1=140.0,
            y1=60.0,
            stops=[
              { offset: 0.0, color: @ui_protocol.Color::hex(0x4F46E5U), },
              { offset: 1.0, color: @ui_protocol.Color::hex(0x06B6D4U), },
            ],
          )
          let pb = @ui_svg.PathBuilder::new()
          pb.move_to(10.0, 50.0)
          pb.quad_to(70.0, 50.0 - lv * 45.0, 130.0, 50.0)
          c.stroke_path(pb.build(), {
            ..@ui_svg.StrokeStyle::solid(
              @ui_protocol.Color::hex(0x4F46E5U),
              width=4.0,
            ),
            paint: grad,
          })
          false
        },
      ),
    ])
  })
  engine.advance(ms=16.0)
  let fb1 = engine.render_framebuffer()
  level.set(0.95)
  engine.advance(ms=16.0)
  assert_eq(engine.stats().nodes_laid_out, 0)
  let fb2 = engine.render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(fb1, fb2, tolerance=2).different_pixels > 40,
  )
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "SvgDocument::parse_checked rejects plain text 404 and empty svg, accepts valid shapes" {
  assert_true(@ui_svg.SvgDocument::parse_checked("Not found") is None)
  assert_true(@ui_svg.SvgDocument::parse_checked("") is None)
  assert_true(
    @ui_svg.SvgDocument::parse_checked("<html><body>404</body></html>") is None,
  )
  assert_true(
    @ui_svg.SvgDocument::parse_checked(
      "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"></svg>",
    )
    is None,
  )
  let empty_doc = @ui_svg.SvgDocument::parse(
    "<svg viewBox=\"0 0 24 24\"><g></g></svg>",
  )
  assert_true(empty_doc.is_empty())

  let valid = @ui_svg.SvgDocument::parse_checked(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"8\" fill=\"#f008\"/></svg>",
  )
  assert_true(valid is Some(_))
  assert_true(!valid.unwrap().is_empty())
}

///|
test "SVG parser supports defs linearGradient, radialGradient, use href, 4-digit hex, and color cascade" {
  // 4-digit #rgba hex parsing
  match @ui_svg.parse_svg_paint("#f008") {
    Some(@ui_svg.SvgPaint::Color(c)) => {
      assert_true(c.r.to_int() >= 250)
      assert_true(c.g.to_int() <= 5)
      assert_true(c.b.to_int() <= 5)
      assert_true(c.a.to_int() >= 120 && c.a.to_int() <= 145)
    }
    _ => assert_true(false)
  }

  // <defs><linearGradient> + url(#grad1)
  let grad_svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><defs><linearGradient id=\"grad1\" x1=\"0%\" y1=\"0%\" x2=\"100%\" y2=\"0%\"><stop offset=\"0%\" stop-color=\"#ff0000\"/><stop offset=\"100%\" stop-color=\"#0000ff\"/></linearGradient></defs><rect x=\"0\" y=\"0\" width=\"24\" height=\"24\" fill=\"url(#grad1)\"/></svg>"
  let grad_doc = @ui_svg.SvgDocument::parse_checked(grad_svg).unwrap()
  let grad_canvas = @ui_svg.VectorCanvas::new(48, 48)
  grad_doc.render_to_canvas(grad_canvas)
  let left_px = grad_canvas.pixel_at(4, 24)
  let right_px = grad_canvas.pixel_at(43, 24)
  assert_true(left_px.r > left_px.b)
  assert_true(right_px.b > right_px.r)

  // <defs><radialGradient> + url(#rad1)
  let rad_svg = "<svg viewBox=\"0 0 24 24\"><defs><radialGradient id=\"rad1\" cx=\"50%\" cy=\"50%\" r=\"50%\"><stop offset=\"0%\" stop-color=\"#00ff00\"/><stop offset=\"100%\" stop-color=\"#0000ff\"/></radialGradient></defs><rect x=\"0\" y=\"0\" width=\"24\" height=\"24\" fill=\"url(#rad1)\"/></svg>"
  let rad_doc = @ui_svg.SvgDocument::parse_checked(rad_svg).unwrap()
  let rad_canvas = @ui_svg.VectorCanvas::new(48, 48)
  rad_doc.render_to_canvas(rad_canvas)
  let center_px = rad_canvas.pixel_at(24, 24)
  let corner_px = rad_canvas.pixel_at(2, 2)
  assert_true(center_px.g > center_px.b)
  assert_true(corner_px.b > corner_px.g)

  // <use href="#dot"> + <use xlink:href="#dot"> + color cascade + self-cycle guard
  let use_svg = "<svg viewBox=\"0 0 24 24\"><defs><circle id=\"dot\" cx=\"4\" cy=\"4\" r=\"3\" fill=\"currentColor\"/></defs><g color=\"#22c55e\"><use href=\"#dot\" x=\"0\" y=\"0\"/><use xlink:href=\"#dot\" x=\"12\" y=\"12\"/></g><use id=\"loop\" href=\"#loop\"/></svg>"
  let use_doc = @ui_svg.SvgDocument::parse_checked(use_svg).unwrap()
  let use_canvas = @ui_svg.VectorCanvas::new(48, 48)
  use_doc.render_to_canvas(use_canvas)
  let p1 = use_canvas.pixel_at(8, 8)
  let p2 = use_canvas.pixel_at(32, 32)
  assert_true(p1.a.to_int() > 200 && p1.g.to_int() > p1.r.to_int())
  assert_true(p2.a.to_int() > 200 && p2.g.to_int() > p2.r.to_int())
}

///|
test "use_icon coalesces simultaneous Iconify fetches, caches results, and handles 404 fallback & embedded files" {
  @ui_svg.clear_icon_markup_cache()
  @ui_svg.clear_embedded_svgs()
  @ui_svg.clear_svg_asset_backend()
  @ui_svg.set_iconify_api_base("https://api.iconify.design")

  // Invalid Iconify names fail synchronously without issuing HTTP requests.
  let mock = @ui_net.MockNetTransport::new(defer_responses=true)
  let sparkles = @ui_svg.icon_iconify_sparkles()
  mock.stub_ok("https://api.iconify.design/lucide/sparkles.svg", sparkles)
  mock.stub_ok("https://api.iconify.design/lucide/bad404.svg", "Not found")
  mock.install()

  let (bad_name, s_bad) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("../bad"))
  })
  assert_true(bad_name.peek() is @ui_svg.IconStatus::Failed(_))
  assert_eq(mock.requests.length(), 0)
  s_bad.dispose()

  // Request coalescing: two simultaneous use_icon calls issue ONLY 1 HTTP request!
  let (st1, scope1) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:sparkles"))
  })
  let (st2, scope2) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:sparkles"))
  })
  assert_eq(st1.peek(), @ui_svg.IconStatus::Loading)
  assert_eq(st2.peek(), @ui_svg.IconStatus::Loading)
  assert_eq(mock.requests.length(), 1)

  // Unmounting waiter 1 must NOT abort waiter 2!
  scope1.dispose()
  let flushed = mock.flush_pending()
  assert_eq(flushed, 1)
  assert_eq(st1.peek(), @ui_svg.IconStatus::Loading)
  assert_eq(st2.peek(), @ui_svg.IconStatus::Ready(sparkles))
  scope2.dispose()

  // Subsequent mount hits in-memory LRU cache immediately with 0 HTTP requests!
  let (st3, scope3) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:sparkles"))
  })
  assert_eq(st3.peek(), @ui_svg.IconStatus::Ready(sparkles))
  assert_eq(mock.requests.length(), 1)
  scope3.dispose()

  // Iconify 200 plain text "Not found" is rejected by parse_checked -> Failed!
  let (st404, scope404) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:bad404"))
  })
  assert_eq(st404.peek(), @ui_svg.IconStatus::Loading)
  let _ = mock.flush_pending()
  assert_true(st404.peek() is @ui_svg.IconStatus::Failed(_))
  scope404.dispose()

  // Embedded static SVG registry works synchronously via IconSource::File.
  @ui_svg.register_embedded_svg("assets/brand.svg", sparkles)
  let (st_emb, scope_emb) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::File("assets/brand.svg"))
  })
  assert_eq(st_emb.peek(), @ui_svg.IconStatus::Ready(sparkles))
  scope_emb.dispose()

  // preload_iconify_icon populates cache ahead of time.
  let palette = @ui_svg.icon_iconify_palette()
  mock.stub_ok("https://api.iconify.design/lucide/palette.svg", palette)
  @ui_svg.preload_iconify_icon("lucide:palette")
  let _ = mock.flush_pending()
  let (st_pre, scope_pre) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:palette"))
  })
  assert_eq(st_pre.peek(), @ui_svg.IconStatus::Ready(palette))
  scope_pre.dispose()

  @ui_net.clear_net_transport()
  @ui_svg.clear_embedded_svgs()
  @ui_svg.clear_icon_markup_cache()
}

///|
test "declarative iconify_icon and svg_file_icon preserve zero layout shift, transition Loading->Ready/Failed, and support color_fn" {
  @engine_core.clear_custom_animators()
  @ui_svg.clear_static_svg_cache()
  @ui_svg.clear_icon_markup_cache()
  @ui_svg.clear_embedded_svgs()
  @ui_svg.set_iconify_api_base("https://api.iconify.design")

  let mock = @ui_net.MockNetTransport::new(defer_responses=true)
  mock.stub_ok(
    "https://api.iconify.design/lucide/rocket.svg",
    @ui_svg.icon_iconify_rocket(),
  )
  mock.stub_ok(
    "https://api.iconify.design/line-md/loading-loop.svg",
    @ui_svg.icon_line_md_loading_loop(),
  )
  mock.stub_error(
    "https://api.iconify.design/lucide/missing.svg",
    @ui_net.NetError::HttpStatus(404, "Not found"),
  )
  mock.install()
  @ui_svg.register_embedded_svg(
    "local/layers.svg",
    @ui_svg.icon_iconify_layers(),
  )

  let fallback_seen = Ref(false)
  let engine = @engine_core.HeadlessApp::new(width=240, height=80)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_dsl.row(gap=8.0, children=[
        @ui_svg.iconify_icon(
          "lucide:rocket",
          size=24.0,
          color_fn=fn(t) { t.accent_primary },
          test_id="ico-rocket",
        ),
        @ui_svg.iconify_icon(
          "line-md:loading-loop",
          size=24.0,
          test_id="ico-anim",
        ),
        @ui_svg.iconify_icon(
          "lucide:missing",
          size=24.0,
          fallback=fn(_err) {
            fallback_seen.val = true
            @ui_dsl.column(
              width=@ui_protocol.Size::Px(24.0),
              height=@ui_protocol.Size::Px(24.0),
              test_id="ico-missing-fb",
            )
          },
          test_id="ico-missing",
        ),
        @ui_svg.svg_file_icon(
          "local/layers.svg",
          size=24.0,
          color_fn=fn(t) { t.text_secondary },
          test_id="ico-file",
        ),
      ])
    })
  })

  // Before flush: layout already reserves exact 24x24 boxes!
  engine.advance(ms=16.0)
  let rect_before = engine.query_rect("ico-rocket").unwrap()
  assert_eq(rect_before.width, (24.0 : Float))
  assert_eq(rect_before.height, (24.0 : Float))
  assert_eq(fallback_seen.val, false)

  // Flush all deferred mock responses: rocket -> Ready, anim -> 120Hz animator, missing -> Failed fallback!
  let _ = mock.flush_pending()
  engine.advance(ms=16.0)
  assert_eq(fallback_seen.val, true)
  assert_true(engine.arena().node_id_by_test_id("ico-missing-fb") is Some(_))
  let rect_after = engine.query_rect("ico-rocket").unwrap()
  assert_eq(rect_after.width, (24.0 : Float))
  assert_eq(rect_after.height, (24.0 : Float))

  // Animated line-md icon should have registered a custom animator and be active!
  assert_true(engine.arena().active_animation_count() >= 1)

  // Switching theme updates color_fn icons with 0 relayouts!
  theme.set(@ui_dsl.ThemeTokens::dark())
  engine.advance(ms=16.0)
  assert_eq(engine.stats().nodes_laid_out, 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
  @ui_net.clear_net_transport()
  @ui_svg.clear_embedded_svgs()
  @ui_svg.clear_icon_markup_cache()
}
