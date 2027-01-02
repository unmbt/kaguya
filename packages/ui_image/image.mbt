///|
/// Phase 15A: Async image loading, decoding, prescaling, and LRU caching
/// pipeline feeding `ui_dsl::image_rgba`.
///
/// 100% pure MoonBit dual-target package (0B Release overhead when unused).
/// Native codecs and disk I/O are injected via `packages/ui_image/native`.

///|
#derive(Eq, @debug.Debug)
pub(all) enum ImageFit {
  Contain
  Cover
  Fill
  ScaleDown
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ImageSource {
  Asset(String)
  Url(String)
  Rgba(Bytes, width~ : Int32, height~ : Int32)
  Encoded(Bytes)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct DecodedImage {
  rgba : Bytes
  width : Int32
  height : Int32
}

///|
pub fn DecodedImage::byte_size(self : DecodedImage) -> Int32 {
  self.rgba.length()
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ImageStatus {
  Loading
  Ready(DecodedImage)
  Failed(String)
}

///|
pub(all) struct ImageBackend {
  read_asset : (String) -> Bytes?
  decode : (Bytes, Int32, Int32) -> Result[DecodedImage, String]
  disk_read : (String) -> Bytes?
  disk_write : (String, Bytes) -> Bool
}

///|
priv struct ImageRuntime {
  mut backend : ImageBackend?
  embedded_assets : Map[String, Bytes]
  mut default_cache : ImageCache
  mut next_image_id : UInt32
  inflight_urls : Map[String, Array[(Result[DecodedImage, String]) -> Unit]]
}

///|
let image_runtime : ImageRuntime = {
  backend: None,
  embedded_assets: Map([]),
  default_cache: ImageCache::new(),
  next_image_id: 10000U,
  inflight_urls: Map([]),
}

///|
pub fn has_image_backend() -> Bool {
  image_runtime.backend is Some(_)
}

///|
pub fn set_image_backend(backend : ImageBackend) -> Unit {
  image_runtime.backend = Some(backend)
}

///|
pub fn clear_image_backend() -> Unit {
  image_runtime.backend = None
}

///|
pub fn register_embedded_asset(path : String, data : Bytes) -> Unit {
  image_runtime.embedded_assets.set(path, data)
}

///|
pub fn clear_embedded_assets() -> Unit {
  image_runtime.embedded_assets.clear()
}

///|
pub fn get_embedded_asset(path : String) -> Bytes? {
  image_runtime.embedded_assets.get(path)
}

///|
pub fn default_image_cache() -> ImageCache {
  image_runtime.default_cache
}

///|
pub fn reset_default_image_cache(max_bytes~ : Int32 = 33554432) -> Unit {
  image_runtime.default_cache = ImageCache::new(max_bytes~)
}

///|
fn alloc_image_id() -> UInt32 {
  let id = image_runtime.next_image_id
  image_runtime.next_image_id = id + 1U
  id
}

///|
priv struct CacheEntry {
  image : DecodedImage
  image_id : UInt32
  mut last_used : UInt64
}

///|
/// In-memory LRU cache for decoded RGBA images with byte budget eviction.
pub struct ImageCache {
  max_bytes : Int32
  priv entries : Map[String, CacheEntry]
  priv mut total_bytes : Int32
  priv mut clock : UInt64
  priv mut hit_count : Int32
  priv mut miss_count : Int32
}

///|
pub fn ImageCache::new(max_bytes~ : Int32 = 33554432) -> ImageCache {
  let budget = if max_bytes <= 0 { 1024 } else { max_bytes }
  {
    max_bytes: budget,
    entries: Map([]),
    total_bytes: 0,
    clock: 0UL,
    hit_count: 0,
    miss_count: 0,
  }
}

///|
pub fn ImageCache::len(self : ImageCache) -> Int32 {
  self.entries.length()
}

///|
pub fn ImageCache::total_bytes(self : ImageCache) -> Int32 {
  self.total_bytes
}

///|
pub fn ImageCache::hits(self : ImageCache) -> Int32 {
  self.hit_count
}

///|
pub fn ImageCache::misses(self : ImageCache) -> Int32 {
  self.miss_count
}

///|
pub fn ImageCache::clear(self : ImageCache) -> Unit {
  self.entries.clear()
  self.total_bytes = 0
}

///|
pub fn ImageCache::get(self : ImageCache, key : String) -> DecodedImage? {
  match self.entries.get(key) {
    Some(entry) => {
      self.clock = self.clock + 1UL
      entry.last_used = self.clock
      self.hit_count = self.hit_count + 1
      Some(entry.image)
    }
    None => {
      self.miss_count = self.miss_count + 1
      None
    }
  }
}

///|
pub fn ImageCache::image_id_of(self : ImageCache, key : String) -> UInt32? {
  match self.entries.get(key) {
    Some(entry) => Some(entry.image_id)
    None => None
  }
}

///|
pub fn ImageCache::put(
  self : ImageCache,
  key : String,
  image : DecodedImage,
) -> Unit {
  let size = image.byte_size()
  let img_id = match self.entries.get(key) {
    Some(existing) => {
      self.total_bytes = self.total_bytes - existing.image.byte_size()
      existing.image_id
    }
    None => alloc_image_id()
  }
  self.clock = self.clock + 1UL
  self.entries.set(key, { image, image_id: img_id, last_used: self.clock, })
  self.total_bytes = self.total_bytes + size
  while self.total_bytes > self.max_bytes && self.entries.length() > 1 {
    let mut oldest_key : String? = None
    let mut oldest_tick : UInt64 = 0xFFFFFFFFFFFFFFFFUL
    for k, v in self.entries {
      if k != key && v.last_used < oldest_tick {
        oldest_tick = v.last_used
        oldest_key = Some(k)
      }
    }
    match oldest_key {
      Some(evict_k) =>
        match self.entries.get(evict_k) {
          Some(evicted) => {
            self.total_bytes = self.total_bytes - evicted.image.byte_size()
            self.entries.remove(evict_k)
          }
          None => break
        }
      None => break
    }
  }
}

///|
/// Prescales an RGBA8 image to fit within `(max_width, max_height)` while
/// preserving aspect ratio (no upscaling). Prevents oversized textures from
/// exhausting the GPU RGBA atlas.
pub fn prescale_rgba(
  rgba : Bytes,
  src_w : Int32,
  src_h : Int32,
  max_w : Int32,
  max_h : Int32,
) -> DecodedImage {
  if src_w <= 0 || src_h <= 0 || rgba.length() < src_w * src_h * 4 {
    return { rgba: Bytes::make(0, b'\x00'), width: 0, height: 0, }
  }
  let need_w = max_w > 0 && src_w > max_w
  let need_h = max_h > 0 && src_h > max_h
  if !need_w && !need_h {
    return { rgba, width: src_w, height: src_h, }
  }
  let scale_w = if max_w > 0 {
    max_w.to_double() / src_w.to_double()
  } else {
    1.0
  }
  let scale_h = if max_h > 0 {
    max_h.to_double() / src_h.to_double()
  } else {
    1.0
  }
  let scale = if scale_w < scale_h { scale_w } else { scale_h }
  let dst_w = {
    let w = (src_w.to_double() * scale).to_int()
    if w < 1 {
      1
    } else {
      w
    }
  }
  let dst_h = {
    let h = (src_h.to_double() * scale).to_int()
    if h < 1 {
      1
    } else {
      h
    }
  }
  let out = FixedArray::make(dst_w * dst_h * 4, b'\x00')
  for dy in 0..<dst_h {
    let sy = dy * src_h / dst_h
    for dx in 0..<dst_w {
      let sx = dx * src_w / dst_w
      let src_off = (sy * src_w + sx) * 4
      let dst_off = (dy * dst_w + dx) * 4
      out[dst_off] = rgba[src_off]
      out[dst_off + 1] = rgba[src_off + 1]
      out[dst_off + 2] = rgba[src_off + 2]
      out[dst_off + 3] = rgba[src_off + 3]
    }
  }
  { rgba: Bytes::from_array(out[:]), width: dst_w, height: dst_h, }
}

///|
fn read_u32_le(b : Bytes, off : Int32) -> Int32 {
  b[off].to_int() |
  (b[off + 1].to_int() << 8) |
  (b[off + 2].to_int() << 16) |
  (b[off + 3].to_int() << 24)
}

///|
fn read_u16_le(b : Bytes, off : Int32) -> Int32 {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
/// Built-in pure MoonBit decoder supporting:
/// - Kaguya raw RGBA header `"KRGA"` + u32le width + u32le height + RGBA bytes
/// - Uncompressed 24-bit and 32-bit BMP (`"BM"`)
/// Other formats (PNG/JPEG/WebP) delegate to the registered native `ImageBackend`.
pub fn decode_image_bytes(
  data : Bytes,
  max_width~ : Int32 = 0,
  max_height~ : Int32 = 0,
) -> Result[DecodedImage, String] {
  if data.length() >= 12 &&
    data[0] == b'K' &&
    data[1] == b'R' &&
    data[2] == b'G' &&
    data[3] == b'A' {
    let w = read_u32_le(data, 4)
    let h = read_u32_le(data, 8)
    if w > 0 && w <= 16384 && h > 0 && h <= 16384 {
      let expected64 = 12L + w.to_int64() * h.to_int64() * 4L
      if expected64 <= data.length().to_int64() {
        let expected = expected64.to_int()
        let rgba = data[12:expected].to_owned()
        return Ok(prescale_rgba(rgba, w, h, max_width, max_height))
      }
    }
    return Err("invalid KRGA payload")
  }
  if data.length() >= 54 && data[0] == b'B' && data[1] == b'M' {
    let pixel_off = read_u32_le(data, 10)
    let w = read_u32_le(data, 18)
    let raw_h = read_u32_le(data, 22)
    let bpp = read_u16_le(data, 28)
    let compression = read_u32_le(data, 30)
    if compression == 0 &&
      w > 0 &&
      w <= 16384 &&
      raw_h != 0 &&
      raw_h != -2147483648 &&
      (bpp == 24 || bpp == 32) {
      let top_down = raw_h < 0
      let h = if raw_h < 0 { -raw_h } else { raw_h }
      if h > 0 && h <= 16384 {
        let bytes_per_px = bpp / 8
        let row_stride64 = (w.to_int64() * bytes_per_px.to_int64() + 3L) /
          4L *
          4L
        let total_src64 = pixel_off.to_int64() + row_stride64 * h.to_int64()
        let out_bytes64 = w.to_int64() * h.to_int64() * 4L
        if pixel_off >= 0 &&
          total_src64 <= data.length().to_int64() &&
          out_bytes64 <= 1073741824L {
          let row_stride = row_stride64.to_int()
          let out = FixedArray::make(out_bytes64.to_int(), b'\xFF')
          for y in 0..<h {
            let src_row = if top_down { y } else { h - 1 - y }
            let row_base = pixel_off + src_row * row_stride
            for x in 0..<w {
              let s = row_base + x * bytes_per_px
              let d = (y * w + x) * 4
              out[d] = data[s + 2]
              out[d + 1] = data[s + 1]
              out[d + 2] = data[s]
              out[d + 3] = if bpp == 32 { data[s + 3] } else { b'\xFF' }
            }
          }
          return Ok(
            prescale_rgba(
              Bytes::from_array(out[:]),
              w,
              h,
              max_width,
              max_height,
            ),
          )
        }
      }
    }
  }
  match image_runtime.backend {
    Some(backend) => (backend.decode)(data, max_width, max_height)
    None => Err("no native image decoder registered for this format")
  }
}

///|
/// Encodes raw RGBA pixels into the lightweight `"KRGA"` container format,
/// useful for static asset embedding (`kaguya bundle`) and disk caching.
pub fn encode_krga(rgba : Bytes, width~ : Int32, height~ : Int32) -> Bytes {
  let buf = Buffer(capacity=12 + rgba.length())
  buf.write_byte(b'K')
  buf.write_byte(b'R')
  buf.write_byte(b'G')
  buf.write_byte(b'A')
  buf.write_byte((width & 0xFF).to_byte())
  buf.write_byte(((width >> 8) & 0xFF).to_byte())
  buf.write_byte(((width >> 16) & 0xFF).to_byte())
  buf.write_byte(((width >> 24) & 0xFF).to_byte())
  buf.write_byte((height & 0xFF).to_byte())
  buf.write_byte(((height >> 8) & 0xFF).to_byte())
  buf.write_byte(((height >> 16) & 0xFF).to_byte())
  buf.write_byte(((height >> 24) & 0xFF).to_byte())
  buf.write_bytesview(rgba[:])
  buf.to_bytes()
}

///|
fn cache_key_for(source : ImageSource, max_w : Int32, max_h : Int32) -> String? {
  match source {
    Asset(path) => Some("asset:\{path}@\{max_w}x\{max_h}")
    Url(url) => Some("url:\{url}@\{max_w}x\{max_h}")
    Rgba(_, ..) | Encoded(_) => None
  }
}

///|
/// Loads an `ImageSource` reactively into a `Signal[ImageStatus]`, checking the
/// memory LRU cache, optional disk cache, embedded asset registry, native asset
/// loader, or `@ui_net.fetch` for URLs.
pub fn use_image(
  source : ImageSource,
  max_decode_width~ : Int32 = 0,
  max_decode_height~ : Int32 = 0,
  cache? : ImageCache,
) -> @ui_reactive.ReadonlySignal[ImageStatus] {
  let active_cache = match cache {
    Some(c) => c
    None => image_runtime.default_cache
  }
  let status : @ui_reactive.Signal[ImageStatus] = @ui_reactive.use_signal(
    ImageStatus::Loading,
  )
  let disposed = Ref(false)
  @ui_reactive.on_cleanup(fn() { disposed.val = true })
  let key_opt = cache_key_for(source, max_decode_width, max_decode_height)
  match key_opt {
    Some(k) =>
      match active_cache.get(k) {
        Some(cached) => {
          status.set(ImageStatus::Ready(cached))
          return status.as_readonly()
        }
        None =>
          match image_runtime.backend {
            Some(backend) =>
              match (backend.disk_read)(k) {
                Some(disk_bytes) =>
                  match
                    decode_image_bytes(
                      disk_bytes,
                      max_width=max_decode_width,
                      max_height=max_decode_height,
                    ) {
                    Ok(decoded) => {
                      active_cache.put(k, decoded)
                      status.set(ImageStatus::Ready(decoded))
                      return status.as_readonly()
                    }
                    Err(_) => ()
                  }
                None => ()
              }
            None => ()
          }
      }
    None => ()
  }
  match source {
    Rgba(bytes, width~, height~) => {
      let scaled = prescale_rgba(
        bytes, width, height, max_decode_width, max_decode_height,
      )
      status.set(ImageStatus::Ready(scaled))
    }
    Encoded(bytes) =>
      match
        decode_image_bytes(
          bytes,
          max_width=max_decode_width,
          max_height=max_decode_height,
        ) {
        Ok(decoded) => status.set(ImageStatus::Ready(decoded))
        Err(msg) => status.set(ImageStatus::Failed(msg))
      }
    Asset(path) => {
      let raw_opt = match get_embedded_asset(path) {
        Some(b) => Some(b)
        None =>
          match image_runtime.backend {
            Some(backend) => (backend.read_asset)(path)
            None => None
          }
      }
      match raw_opt {
        Some(raw) =>
          match
            decode_image_bytes(
              raw,
              max_width=max_decode_width,
              max_height=max_decode_height,
            ) {
            Ok(decoded) => {
              match key_opt {
                Some(k) => active_cache.put(k, decoded)
                None => ()
              }
              status.set(ImageStatus::Ready(decoded))
            }
            Err(msg) => status.set(ImageStatus::Failed(msg))
          }
        None => status.set(ImageStatus::Failed("asset not found: \{path}"))
      }
    }
    Url(url) => {
      let inflight_key = match key_opt {
        Some(k) => k
        None => url
      }
      let on_settled = fn(outcome : Result[DecodedImage, String]) {
        if disposed.val {
          return
        }
        match outcome {
          Ok(decoded) => status.set(ImageStatus::Ready(decoded))
          Err(msg) => status.set(ImageStatus::Failed(msg))
        }
      }
      match image_runtime.inflight_urls.get(inflight_key) {
        Some(waiters) => waiters.push(on_settled)
        None => {
          let waiters : Array[(Result[DecodedImage, String]) -> Unit] = [
            on_settled,
          ]
          image_runtime.inflight_urls[inflight_key] = waiters
          let cancel = @ui_net.CancelToken::new()
          let _ = cancel.bind_to_scope()
          let _ = @ui_net.fetch(@ui_net.HttpRequest::get(url), cancel~, on_complete=fn(
            res,
          ) {
            let settled_waiters = match
              image_runtime.inflight_urls.get(inflight_key) {
              Some(ws) => {
                image_runtime.inflight_urls.remove(inflight_key)
                ws
              }
              None => []
            }
            let outcome : Result[DecodedImage, String] = match res {
              Ok(resp) =>
                if resp.is_ok() {
                  match
                    decode_image_bytes(
                      resp.body,
                      max_width=max_decode_width,
                      max_height=max_decode_height,
                    ) {
                    Ok(decoded) => {
                      match key_opt {
                        Some(k) => {
                          active_cache.put(k, decoded)
                          match image_runtime.backend {
                            Some(backend) => {
                              let _ = (backend.disk_write)(
                                k,
                                encode_krga(
                                  decoded.rgba,
                                  width=decoded.width,
                                  height=decoded.height,
                                ),
                              )
                            }
                            None => ()
                          }
                        }
                        None => ()
                      }
                      Ok(decoded)
                    }
                    Err(msg) => Err(msg)
                  }
                } else {
                  Err("HTTP \{resp.status} loading \{url}")
                }
              Err(err) => Err(@debug.to_string(err))
            }
            for w in settled_waiters {
              w(outcome)
            }
          })
        }
      }
    }
  }
  status.as_readonly()
}

///|
/// Compute rendered `(width, height)` for an image with intrinsic size `(intrinsic_w, intrinsic_h)`
/// inside a container `(container_w, container_h)` according to `ImageFit`.
pub fn compute_image_fit_rect(
  fit : ImageFit,
  container_w : Float,
  container_h : Float,
  intrinsic_w : Float,
  intrinsic_h : Float,
) -> (Float, Float) {
  let safe_cw = if container_w == container_w && container_w > (0.0 : Float) {
    container_w
  } else {
    (0.0 : Float)
  }
  let safe_ch = if container_h == container_h && container_h > (0.0 : Float) {
    container_h
  } else {
    (0.0 : Float)
  }
  if !(intrinsic_w == intrinsic_w &&
    intrinsic_h == intrinsic_h &&
    intrinsic_w > (0.0 : Float) &&
    intrinsic_h > (0.0 : Float)) {
    return (safe_cw, safe_ch)
  }
  let cw = if safe_cw > (0.0 : Float) { safe_cw } else { intrinsic_w }
  let ch = if safe_ch > (0.0 : Float) { safe_ch } else { intrinsic_h }
  match fit {
    Fill => (cw, ch)
    Contain => {
      let sx = cw / intrinsic_w
      let sy = ch / intrinsic_h
      let scale = if sx < sy { sx } else { sy }
      (intrinsic_w * scale, intrinsic_h * scale)
    }
    Cover => {
      let sx = cw / intrinsic_w
      let sy = ch / intrinsic_h
      let scale = if sx > sy { sx } else { sy }
      (intrinsic_w * scale, intrinsic_h * scale)
    }
    ScaleDown => {
      let sx = cw / intrinsic_w
      let sy = ch / intrinsic_h
      let contain_s = if sx < sy { sx } else { sy }
      let scale = if contain_s < (1.0 : Float) {
        contain_s
      } else {
        (1.0 : Float)
      }
      (intrinsic_w * scale, intrinsic_h * scale)
    }
  }
}

///|
/// High-level reactive Image component supporting local/embedded assets, remote
/// URLs, prescaling, LRU caching, true `ImageFit` (`Contain`/`Cover`/`Fill`/`ScaleDown`),
/// and custom placeholder/fallback views.
pub fn image(
  source : ImageSource,
  width? : @ui_protocol.Size,
  height? : @ui_protocol.Size,
  max_decode_width~ : Int32 = 0,
  max_decode_height~ : Int32 = 0,
  fit~ : ImageFit = ImageFit::Contain,
  radius~ : Float = 0.0,
  opacity~ : Float = 1.0,
  previewable~ : Bool = false,
  placeholder? : () -> @ui_dsl.Node,
  fallback? : (String) -> @ui_dsl.Node,
  cache? : ImageCache,
  test_id? : String,
) -> @ui_dsl.Node {
  let active_cache = match cache {
    Some(c) => c
    None => image_runtime.default_cache
  }
  let key_opt = cache_key_for(source, max_decode_width, max_decode_height)
  let status = use_image(source, max_decode_width~, max_decode_height~, cache?)
  let fallback_img_id : Ref[UInt32] = Ref(0U)
  let preview_open = @ui_reactive.use_signal(false)
  let explicit_w : Float? = match width {
    Some(@ui_protocol.Size::Px(w)) => Some(w)
    _ => None
  }
  let explicit_h : Float? = match height {
    Some(@ui_protocol.Size::Px(h)) => Some(h)
    _ => None
  }
  let container_style = @ui_dsl.Style::of([
    @ui_dsl.align(@ui_protocol.Align::Center),
    @ui_dsl.justify(@ui_protocol.Justify::Center),
    @ui_dsl.clip_overflow(),
    @ui_dsl.radius(radius),
  ])
  let content = @ui_dsl.show(
    fn() { status.get() is ImageStatus::Ready(_) },
    fn() {
      match status.peek() {
        ImageStatus::Ready(decoded) => {
          let img_id = match key_opt {
            Some(k) =>
              match active_cache.image_id_of(k) {
                Some(shared_id) => shared_id
                None => {
                  if fallback_img_id.val == 0U {
                    fallback_img_id.val = alloc_image_id()
                  }
                  fallback_img_id.val
                }
              }
            None => {
              if fallback_img_id.val == 0U {
                fallback_img_id.val = alloc_image_id()
              }
              fallback_img_id.val
            }
          }
          let iw = Float::from_int(decoded.width)
          let ih = Float::from_int(decoded.height)
          let (target_w, target_h) : (@ui_protocol.Size?, @ui_protocol.Size?) = match
            (explicit_w, explicit_h) {
            (Some(cw), Some(ch)) => {
              let (rw, rh) = compute_image_fit_rect(fit, cw, ch, iw, ih)
              (Some(@ui_protocol.Size::Px(rw)), Some(@ui_protocol.Size::Px(rh)))
            }
            (Some(cw), None) =>
              match fit {
                Fill => (Some(@ui_protocol.Size::Px(cw)), height)
                ScaleDown => {
                  let s = if iw > (0.0 : Float) && cw < iw {
                    cw / iw
                  } else {
                    (1.0 : Float)
                  }
                  (
                    Some(@ui_protocol.Size::Px(iw * s)),
                    Some(@ui_protocol.Size::Px(ih * s)),
                  )
                }
                Contain | Cover =>
                  if iw > (0.0 : Float) {
                    let s = cw / iw
                    (
                      Some(@ui_protocol.Size::Px(cw)),
                      Some(@ui_protocol.Size::Px(ih * s)),
                    )
                  } else {
                    (Some(@ui_protocol.Size::Px(cw)), height)
                  }
              }
            (None, Some(ch)) =>
              match fit {
                Fill => (width, Some(@ui_protocol.Size::Px(ch)))
                ScaleDown => {
                  let s = if ih > (0.0 : Float) && ch < ih {
                    ch / ih
                  } else {
                    (1.0 : Float)
                  }
                  (
                    Some(@ui_protocol.Size::Px(iw * s)),
                    Some(@ui_protocol.Size::Px(ih * s)),
                  )
                }
                Contain | Cover =>
                  if ih > (0.0 : Float) {
                    let s = ch / ih
                    (
                      Some(@ui_protocol.Size::Px(iw * s)),
                      Some(@ui_protocol.Size::Px(ch)),
                    )
                  } else {
                    (width, Some(@ui_protocol.Size::Px(ch)))
                  }
              }
            (None, None) => (width, height)
          }
          let img_node = @ui_dsl.image_rgba(
            decoded.rgba,
            img_width=decoded.width,
            img_height=decoded.height,
            image_id=img_id,
            width?=target_w,
            height?=target_h,
            radius=if fit == ImageFit::Cover { (0.0 : Float) } else { radius },
            opacity~,
          )
          if fit == ImageFit::Cover {
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.h_fill(),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.clip_overflow(),
                @ui_dsl.pointer_events_none(),
              ]),
              children=[img_node],
            )
          } else {
            img_node
          }
        }
        _ => @ui_dsl.column()
      }
    },
    fallback=fn() {
      @ui_dsl.show(
        fn() { status.get() is ImageStatus::Failed(_) },
        fn() {
          let msg = match status.peek() {
            ImageStatus::Failed(m) => m
            _ => ""
          }
          match fallback {
            Some(render_fb) => render_fb(msg)
            None =>
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                ]),
                width?,
                height?,
                radius~,
                children=[@ui_dsl.text(msg, size=12.0)],
              )
          }
        },
        fallback=fn() {
          match placeholder {
            Some(render_ph) => render_ph()
            None =>
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                ]),
                width?,
                height?,
                radius~,
              )
          }
        },
      )
    },
  )
  let box = @ui_dsl.column(style=container_style, width?, height?, test_id?, children=[
    content,
  ])
  if !previewable {
    box
  } else {
    @ui_protocol.emit_set_visual(box.id(), {
      ..@ui_protocol.VisualStyle::empty(),
      cursor: Some(@ui_protocol.CursorIcon::Pointer),
    })
    let open_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if status.peek() is ImageStatus::Ready(_) {
            preview_open.set(true)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      box.id(),
      @ui_protocol.EventKind::Click,
      open_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(open_hid) })
    let lightbox = @ui_dsl.show(fn() { preview_open.get() }, fn() {
      match status.peek() {
        ImageStatus::Ready(decoded) => {
          let img_id = match key_opt {
            Some(k) =>
              match active_cache.image_id_of(k) {
                Some(shared_id) => shared_id
                None => fallback_img_id.val
              }
            None => fallback_img_id.val
          }
          let (vp_w, vp_h) = @ui_protocol.viewport_size()
          let max_w = if vp_w > (120.0 : Float) {
            vp_w - (80.0 : Float)
          } else {
            (640.0 : Float)
          }
          let max_h = if vp_h > (120.0 : Float) {
            vp_h - (80.0 : Float)
          } else {
            (480.0 : Float)
          }
          let (rw, rh) = compute_image_fit_rect(
            ImageFit::ScaleDown,
            max_w,
            max_h,
            Float::from_int(decoded.width),
            Float::from_int(decoded.height),
          )
          let overlay_tid = match test_id {
            Some(tid) => Some("\{tid}-lightbox")
            None => Some("image-lightbox")
          }
          let bd = @ui_dsl.overlay(
            position=@ui_protocol.PositionMode::Fixed,
            top=0.0,
            right=0.0,
            bottom=0.0,
            left=0.0,
            z_index=720,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::Center,
            bg=@ui_protocol.Color::rgba(0, 0, 0, 0.78),
            test_id?=overlay_tid,
            children=[
              @ui_dsl.image_rgba(
                decoded.rgba,
                img_width=decoded.width,
                img_height=decoded.height,
                image_id=img_id,
                width=@ui_protocol.Size::Px(rw),
                height=@ui_protocol.Size::Px(rh),
                radius=6.0,
              ),
            ],
          )
          @ui_protocol.emit_set_semantics(bd.id(), {
            role: Some(@ui_protocol.A11yRole::Dialog),
            label: Some("Image preview"),
            value: None,
            description: None,
            state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
          })
          @ui_protocol.request_focus(bd.id())
          let close_hid = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::Click,
                ..
              ) => preview_open.set(false)
              @ui_protocol.EventFrame::Key(
                kind=@ui_protocol.EventKind::KeyDown,
                key_code~,
                ..
              ) if key_code == @ui_protocol.KEY_ESCAPE =>
                preview_open.set(false)
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            bd.id(),
            @ui_protocol.EventKind::Click,
            close_hid,
          )
          @ui_protocol.emit_bind_event(
            bd.id(),
            @ui_protocol.EventKind::KeyDown,
            close_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(close_hid)
          })
          bd
        }
        _ => @ui_dsl.column()
      }
    })
    @ui_dsl.group(children=[box, lightbox])
  }
}
