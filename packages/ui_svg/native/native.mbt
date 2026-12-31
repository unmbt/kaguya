///|
#borrow(path_utf8)
extern "c" fn kaguya_svg_read_file(path_utf8 : Bytes) -> Bytes = "kaguya_svg_read_file"

///|
#borrow(path_utf8, content)
extern "c" fn kaguya_svg_atomic_write_file(
  path_utf8 : Bytes,
  content : Bytes,
) -> Int32 = "kaguya_svg_atomic_write_file"

///|
#borrow(path_utf8)
extern "c" fn kaguya_svg_remove_file(path_utf8 : Bytes) -> Int32 = "kaguya_svg_remove_file"

///|
fn read_utf8_file(path : String) -> String? {
  let raw = kaguya_svg_read_file(@utf8.encode(path))
  if raw.length() == 0 {
    return None
  }
  Some(@utf8.decode(raw[:])) catch {
    _ => None
  }
}

///|
fn is_absolute_path(path : String) -> Bool {
  if path.has_prefix("/") || path.has_prefix("\\") {
    return true
  }
  let chars : Array[Char] = []
  for ch in path {
    chars.push(ch)
  }
  chars.length() >= 2 && chars[1] == ':'
}

///|
fn join_root_path(root : String, rel : String) -> String {
  if root.length() == 0 || root == "." {
    return rel
  }
  if root.has_suffix("/") || root.has_suffix("\\") {
    root + rel
  } else {
    "\{root}/\{rel}"
  }
}

///|
fn cache_filename_for_key(key : String) -> String {
  let sb = StringBuilder()
  for ch in key {
    if ch == ':' {
      sb.write_string("__")
    } else if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  sb.write_string(".svg")
  sb.to_string()
}

///|
fn resolve_cache_path(cache_dir : String, key : String) -> String {
  join_root_path(cache_dir, cache_filename_for_key(key))
}

///|
/// Remove a cached Iconify SVG file (`{cache_dir}/{prefix}__{name}.svg`) from disk.
pub fn remove_cached_svg(
  icon_name : String,
  cache_dir~ : String = ".kaguya_svg_cache",
) -> Bool {
  let full_path = resolve_cache_path(cache_dir, icon_name)
  kaguya_svg_remove_file(@utf8.encode(full_path)) != 0
}

///|
/// Install the native OS filesystem & atomic disk-cache backend into `packages/ui_svg`.
/// - Local `.svg` files are resolved across `asset_roots` (or direct path).
/// - Fetched Iconify SVGs (`"prefix:name"`) are atomically cached under `{cache_dir}/{prefix}__{name}.svg`.
pub fn install_native_svg_backend(
  cache_dir~ : String = ".kaguya_svg_cache",
  asset_roots~ : Array[String] = ["."],
) -> Unit {
  let roots = asset_roots.copy()
  @ui_svg.set_svg_asset_backend({
    read_file: fn(path) {
      if is_absolute_path(path) {
        return read_utf8_file(path)
      }
      for root in roots {
        let candidate = join_root_path(root, path)
        if read_utf8_file(candidate) is Some(content) {
          return Some(content)
        }
      }
      read_utf8_file(path)
    },
    cache_read: fn(key) { read_utf8_file(resolve_cache_path(cache_dir, key)) },
    cache_write: fn(key, markup) {
      let full_path = resolve_cache_path(cache_dir, key)
      kaguya_svg_atomic_write_file(
        @utf8.encode(full_path),
        @utf8.encode(markup),
      ) !=
      0
    },
  })
}
