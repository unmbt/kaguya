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

///|
test "Phase 21B: compute_image_fit_rect handles Contain, Cover, Fill, ScaleDown and previewable lightbox" {
  // 200x100 image inside 100x100 box
  assert_eq(
    @ui_image.compute_image_fit_rect(
      @ui_image.ImageFit::Fill,
      100.0,
      100.0,
      200.0,
      100.0,
    ),
    ((100.0 : Float), (100.0 : Float)),
  )
  assert_eq(
    @ui_image.compute_image_fit_rect(
      @ui_image.ImageFit::Contain,
      100.0,
      100.0,
      200.0,
      100.0,
    ),
    ((100.0 : Float), (50.0 : Float)),
  )
  assert_eq(
    @ui_image.compute_image_fit_rect(
      @ui_image.ImageFit::Cover,
      100.0,
      100.0,
      200.0,
      100.0,
    ),
    ((200.0 : Float), (100.0 : Float)),
  )
  // 40x20 image inside 100x100 box: ScaleDown must not upscale beyond 1.0x
  assert_eq(
    @ui_image.compute_image_fit_rect(
      @ui_image.ImageFit::ScaleDown,
      100.0,
      100.0,
      40.0,
      20.0,
    ),
    ((40.0 : Float), (20.0 : Float)),
  )

  @ui_protocol.reset_bridge()
  let tid_map : Map[String, @ui_protocol.NodeId] = Map([])
  let click_h : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_map[test_id] = id
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::Click,
        handler_id~,
      ) => click_h[id.value] = handler_id
      _ => ()
    }
  })
  let px = Bytes::from_array([
    b'\xFF', b'\x00', b'\x00', b'\xFF', b'\x00', b'\xFF', b'\x00', b'\xFF',
  ])
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_image.image(
      @ui_image.ImageSource::Rgba(px, width=2, height=1),
      width=@ui_protocol.Size::Px(100.0),
      height=@ui_protocol.Size::Px(100.0),
      fit=@ui_image.ImageFit::Contain,
      previewable=true,
      test_id="fit-img",
    )
  })
  // Initially lightbox is not mounted
  assert_true(!tid_map.contains("fit-img-lightbox"))
  let img_id = tid_map.get("fit-img").unwrap()
  let hid = click_h.get(img_id.value).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(tid_map.contains("fit-img-lightbox"))
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Audit regression: decode_image_bytes guards Int32 overflow in KRGA and BMP headers & fit_rect guards invalid dims" {
  // Malformed KRGA with width=65536, height=65536 (w*h*4 overflows 32-bit int!)
  let bad_krga = Bytes::from_array([
    b'K', b'R', b'G', b'A', b'\x00', b'\x00', b'\x01', b'\x00', b'\x00', b'\x00',
    b'\x01', b'\x00',
  ])
  assert_true(@ui_image.decode_image_bytes(bad_krga) is Err(_))

  // Malformed BMP with raw_h = -2147483648 (INT32_MIN negation UB)
  let bmp : Array[Byte] = Array::make(54, b'\x00')
  bmp[0] = b'B'
  bmp[1] = b'M'
  bmp[10] = b'\x36' // pixel_offset = 54
  bmp[14] = b'\x28' // dib_size = 40
  bmp[18] = b'\x02' // width = 2
  bmp[25] = b'\x80' // raw_h = 0x80000000 = -2147483648
  bmp[28] = b'\x18' // 24 bpp
  assert_true(@ui_image.decode_image_bytes(Bytes::from_array(bmp)) is Err(_))

  // Invalid intrinsic dims clamp to safe 0x0; negative container width falls back to safe positive intrinsic dims
  let (rw0, rh0) = @ui_image.compute_image_fit_rect(
    @ui_image.ImageFit::Contain,
    -100.0,
    50.0,
    -10.0,
    10.0,
  )
  assert_eq(rw0, (0.0 : Float))
  assert_eq(rh0, (50.0 : Float))
  let (rw1, rh1) = @ui_image.compute_image_fit_rect(
    @ui_image.ImageFit::Contain,
    -100.0,
    50.0,
    10.0,
    10.0,
  )
  assert_eq(rw1, (10.0 : Float))
  assert_eq(rh1, (10.0 : Float))
}
