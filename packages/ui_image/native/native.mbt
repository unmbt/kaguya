///|
#borrow(path)
extern "c" fn c_img_read_file(path : Bytes) -> Bytes = "kaguya_img_read_file"

///|
#borrow(path, data)
extern "c" fn c_img_write_file(path : Bytes, data : Bytes) -> Int32 = "kaguya_img_write_file"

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
/// Installs the native filesystem asset loader and disk cache backend into
/// `packages/ui_image`.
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
    decode: fn(_bytes, _max_w, _max_h) {
      Err("unsupported encoded image format (use KRGA or 24/32-bit BMP)")
    },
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
