///|
test "ui_svg/native atomically caches Iconify SVGs on disk and reads local SVG files via asset_roots and direct path" {
  let cache_dir = "_build/test_ui_svg_native/cache"
  let sample_svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"currentColor\"/></svg>"

  @ui_svg.clear_embedded_svgs()
  @ui_svg.clear_icon_markup_cache()
  @ui_svg.set_iconify_api_base("https://api.iconify.design")
  let _ = @native.remove_cached_svg("lucide:star", cache_dir~)
  @native.install_native_svg_backend(cache_dir~, asset_roots=[cache_dir])

  // 1. Fetch via MockNetTransport -> populates both memory LRU and atomic disk cache `{cache_dir}/lucide__star.svg`.
  let mock = @ui_net.MockNetTransport::new(defer_responses=false)
  mock.stub_ok("https://api.iconify.design/lucide/star.svg", sample_svg)
  mock.install()

  let (status1, scope1) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:star"))
  })
  assert_eq(status1.peek(), @ui_svg.IconStatus::Ready(sample_svg))
  assert_eq(mock.requests.length(), 1)
  scope1.dispose()

  // 2. Clear in-memory cache and remove network transport -> must hit atomic disk cache cleanly!
  @ui_svg.clear_icon_markup_cache()
  @ui_net.clear_net_transport()

  let (status2, scope2) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::Iconify("lucide:star"))
  })
  assert_eq(status2.peek(), @ui_svg.IconStatus::Ready(sample_svg))
  scope2.dispose()

  // 3. Read `{cache_dir}/lucide__star.svg` via IconSource::File using asset_roots relative lookup.
  let (file_rel, scope3) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::File("lucide__star.svg"))
  })
  assert_eq(file_rel.peek(), @ui_svg.IconStatus::Ready(sample_svg))
  scope3.dispose()

  // 4. Read `{cache_dir}/lucide__star.svg` via direct path.
  let (file_direct, scope4) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::File("\{cache_dir}/lucide__star.svg"))
  })
  assert_eq(file_direct.peek(), @ui_svg.IconStatus::Ready(sample_svg))
  scope4.dispose()

  // 5. Missing file returns Failed cleanly.
  let (missing, scope5) = @ui_reactive.with_scope(fn() {
    @ui_svg.use_icon(@ui_svg.IconSource::File("does_not_exist_12345.svg"))
  })
  assert_true(missing.peek() is @ui_svg.IconStatus::Failed(_))
  scope5.dispose()

  let _ = @native.remove_cached_svg("lucide:star", cache_dir~)
  @ui_svg.clear_svg_asset_backend()
  @ui_svg.clear_icon_markup_cache()
}
