///|
test "ui_image: KRGA encode/decode + prescale_rgba preserves aspect ratio" {
  let w = 8
  let h = 4
  let rgba = FixedArray::make(w * h * 4, b'\xAA')
  let encoded = @ui_image.encode_krga(
    Bytes::from_array(rgba[:]),
    width=w,
    height=h,
  )
  let decoded = @ui_image.decode_image_bytes(encoded, max_width=4, max_height=4)
  match decoded {
    Ok(img) => {
      assert_eq(img.width, 4)
      assert_eq(img.height, 2)
      assert_eq(img.byte_size(), 32)
    }
    Err(e) => fail("unexpected decode error: \{e}")
  }
}

///|
test "ui_image: LRU cache evicts oldest entry beyond byte budget" {
  let cache = @ui_image.ImageCache::new(max_bytes=40)
  let img_a : @ui_image.DecodedImage = {
    rgba: Bytes::make(16, b'\x00'),
    width: 2,
    height: 2,
  }
  let img_b : @ui_image.DecodedImage = {
    rgba: Bytes::make(16, b'\x00'),
    width: 2,
    height: 2,
  }
  let img_c : @ui_image.DecodedImage = {
    rgba: Bytes::make(16, b'\x00'),
    width: 2,
    height: 2,
  }
  cache.put("a", img_a)
  cache.put("b", img_b)
  assert_true(cache.get("a") is Some(_))
  cache.put("c", img_c)
  assert_true(cache.get("b") is None)
  assert_true(cache.get("a") is Some(_))
  assert_true(cache.get("c") is Some(_))
  assert_eq(cache.len(), 2)
  assert_eq(cache.total_bytes(), 32)
}

///|
test "ui_image: use_image loads embedded asset and remote URL via MockNetTransport" {
  @ui_image.clear_embedded_assets()
  let cache = @ui_image.ImageCache::new()
  let sample = @ui_image.encode_krga(
    Bytes::make(16, b'\xFF'),
    width=2,
    height=2,
  )
  @ui_image.register_embedded_asset("logo.krga", sample)
  let mock = @ui_net.MockNetTransport::new(defer_responses=true)
  mock.routes.set(
    "https://cdn.example/avatar.krga",
    Ok({ status: 200, headers: Map([]), body: sample, }),
  )
  mock.install()
  let ((status_asset, status_url), scope) = @ui_reactive.with_detached_scope(fn() {
    let a = @ui_image.use_image(
      @ui_image.ImageSource::Asset("logo.krga"),
      cache~,
    )
    let u = @ui_image.use_image(
      @ui_image.ImageSource::Url("https://cdn.example/avatar.krga"),
      cache~,
    )
    (a, u)
  })
  assert_true(status_asset.peek() is @ui_image.ImageStatus::Ready(_))
  assert_true(status_url.peek() is @ui_image.ImageStatus::Loading)
  assert_eq(mock.flush_pending(), 1)
  assert_true(status_url.peek() is @ui_image.ImageStatus::Ready(_))
  scope.dispose()
  @ui_net.clear_net_transport()
  @ui_image.clear_embedded_assets()
}
