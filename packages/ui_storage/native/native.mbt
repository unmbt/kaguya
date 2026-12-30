///|
#borrow(app_name)
extern "c" fn kaguya_storage_prefs_path(app_name : Bytes) -> Bytes = "kaguya_storage_prefs_path"

///|
#borrow(path_utf8)
extern "c" fn kaguya_storage_read_file(path_utf8 : Bytes) -> Bytes = "kaguya_storage_read_file"

///|
#borrow(path_utf8, content)
extern "c" fn kaguya_storage_atomic_write_file(
  path_utf8 : Bytes,
  content : Bytes,
) -> Int32 = "kaguya_storage_atomic_write_file"

///|
#borrow(target_utf8, secret_utf8)
extern "c" fn kaguya_storage_secure_set(
  target_utf8 : Bytes,
  secret_utf8 : Bytes,
) -> Int32 = "kaguya_storage_secure_set"

///|
#borrow(target_utf8)
extern "c" fn kaguya_storage_secure_get(target_utf8 : Bytes) -> Bytes = "kaguya_storage_secure_get"

///|
#borrow(target_utf8)
extern "c" fn kaguya_storage_secure_delete(target_utf8 : Bytes) -> Int32 = "kaguya_storage_secure_delete"

///|
fn load_prefs_map(path_bytes : Bytes) -> Map[String, String] {
  let raw = kaguya_storage_read_file(path_bytes)
  if raw.length() == 0 {
    return {}
  }
  let map : Map[String, String] = Map([])
  try {
    let text = @utf8.decode(raw[:])
    let parsed = @json.parse(text)
    if parsed is @json.Json::Object(obj) {
      obj.each(fn(k, v) { if v is @json.Json::String(s) { map[k] = s } })
    }
  } catch {
    _ => ()
  }
  map
}

///|
fn save_prefs_map(path_bytes : Bytes, map : Map[String, String]) -> Bool {
  let obj : Map[String, @json.Json] = Map([])
  map.each(fn(k, v) { obj[k] = @json.Json::string(v) })
  let encoded = @utf8.encode(@json.Json::object(obj).stringify())
  kaguya_storage_atomic_write_file(path_bytes, encoded) != 0
}

///|
/// Install the OS-native atomic file Preferences + Windows CredMan SecureStore backend into `ui_storage`.
pub fn install_native_storage(app_name~ : String = "kaguya") -> Unit {
  let path_bytes = kaguya_storage_prefs_path(@utf8.encode(app_name))
  let cache = load_prefs_map(path_bytes)
  @ui_storage.set_storage_backend({
    name: "native",
    pref_get: fn(k) { cache.get(k) },
    pref_set: fn(k, v) {
      cache[k] = v
      save_prefs_map(path_bytes, cache)
    },
    pref_remove: fn(k) {
      if !cache.contains(k) {
        return false
      }
      cache.remove(k)
      save_prefs_map(path_bytes, cache)
    },
    pref_keys: fn() {
      let out : Array[String] = []
      cache.each(fn(k, _) { out.push(k) })
      out
    },
    secure_get: fn(service, account) {
      let target = @utf8.encode("kaguya:\{service}:\{account}")
      let raw = kaguya_storage_secure_get(target)
      if raw.length() == 0 {
        None
      } else {
        Some(@utf8.decode(raw[:])) catch {
          _ => None
        }
      }
    },
    secure_set: fn(service, account, secret) {
      let target = @utf8.encode("kaguya:\{service}:\{account}")
      kaguya_storage_secure_set(target, @utf8.encode(secret)) != 0
    },
    secure_delete: fn(service, account) {
      let target = @utf8.encode("kaguya:\{service}:\{account}")
      kaguya_storage_secure_delete(target) != 0
    },
    db_exec: fn(_sql, _params) {
      Err("Attach a LocalDb SQLite driver via StorageBackend")
    },
    db_query: fn(_sql, _params) {
      Err("Attach a LocalDb SQLite driver via StorageBackend")
    },
  })
}
