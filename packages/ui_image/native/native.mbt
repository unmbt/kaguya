///|
#borrow(path)
extern "c" fn c_img_read_file(path : Bytes) -> Bytes = "kaguya_img_read_file"

///|
#borrow(path, data)
extern "c" fn c_img_write_file(path : Bytes, data : Bytes) -> Int32 = "kaguya_img_write_file"

///|
#borrow(data)
extern "c" fn c_img_decode_native(
  data : Bytes,
  max_w : Int32,
  max_h : Int32,
) -> Bytes = "kaguya_img_decode_native"

///|
fn read_u32_le(b : Bytes, off : Int32) -> Int32 {
  b[off].to_int() |
  (b[off + 1].to_int() << 8) |
  (b[off + 2].to_int() << 16) |
  (b[off + 3].to_int() << 24)
}

///|
fn decode_native_bytes(
  bytes : Bytes,
  max_w : Int32,
  max_h : Int32,
) -> Result[@ui_image.DecodedImage, String] {
  let raw = c_img_decode_native(bytes, max_w, max_h)
  if raw.length() < 8 {
    return Err("native image decoder failed to decode image payload")
  }
  let w = read_u32_le(raw, 0)
  let h = read_u32_le(raw, 4)
  let expected = 8 + w * h * 4
  if w <= 0 || h <= 0 || raw.length() < expected {
    return Err("native image decoder returned invalid image dimensions")
  }
  let rgba = raw[8:expected].to_owned()
  let img : @ui_image.DecodedImage = { rgba, width: w, height: h, }
  Ok(img)
}

///|
fn sanitize_cache_key(key : String) -> String {
  let sb = StringBuilder()
  for ch in key {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '_' ||
      ch == '-' {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  sb.to_string()
}

///|
/// Read and decode a local image file (JPEG, PNG, WebP, GIF, BMP, or KRGA) into
/// straight RGBA8 pixels, optionally prescaling to fit `(max_width, max_height)`
/// while preserving aspect ratio.
pub fn decode_file_rgba(
  path : String,
  max_width~ : Int32 = 0,
  max_height~ : Int32 = 0,
) -> @ui_image.DecodedImage? {
  let raw = c_img_read_file(@utf8.encode(path))
  if raw.length() == 0 {
    return None
  }
  match @ui_image.decode_image_bytes(raw, max_width~, max_height~) {
    Ok(img) => Some(img)
    Err(_) =>
      if @ui_image.has_image_backend() {
        None
      } else {
        match decode_native_bytes(raw, max_width, max_height) {
          Ok(img) => Some(img)
          Err(_) => None
        }
      }
  }
}

///|
/// Installs the native filesystem asset loader, OS image codec (Windows WIC:
/// JPEG/PNG/WebP/GIF/BMP), and disk cache backend into `packages/ui_image`.
pub fn install_native_image_backend(
  cache_dir~ : String = ".kaguya_img_cache",
) -> Unit {
  @ui_image.set_image_backend({
    read_asset: fn(path) {
      let raw = c_img_read_file(@utf8.encode(path))
      if raw.length() == 0 {
        None
      } else {
        Some(raw)
      }
    },
    decode: fn(bytes, max_w, max_h) { decode_native_bytes(bytes, max_w, max_h) },
    disk_read: fn(key) {
      let file = "\{cache_dir}/\{sanitize_cache_key(key)}.krga"
      let raw = c_img_read_file(@utf8.encode(file))
      if raw.length() == 0 {
        None
      } else {
        Some(raw)
      }
    },
    disk_write: fn(key, data) {
      let file = "\{cache_dir}/\{sanitize_cache_key(key)}.krga"
      c_img_write_file(@utf8.encode(file), data) != 0
    },
  })
}
