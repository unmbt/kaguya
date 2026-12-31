///|
/// Low-level persistence driver interface: implement `read` / `write` / `remove` in ~10 lines
/// to persist any `ui_store` to any storage medium.
pub(all) struct PersistDriver {
  name : String
  read : (String) -> String?
  write : (String, String) -> Bool
  remove : (String) -> Bool
}

///|
/// Configuration for `create_persist_plugin` and all built-in storage plugins.
pub(all) struct PersistOptions {
  key : String?
  paths : Array[String]?
  version : Int32
  migrate : ((Int32, @json.Json) -> @json.Json)?
  serializer : ((@json.Json) -> String)?
  deserializer : ((String) -> @json.Json?)?
  opt_in_only : Bool
}

///|
/// Construct `PersistOptions` with sensible defaults (`version = 1`, all fields persisted).
pub fn PersistOptions::default(
  key? : String,
  paths? : Array[String],
  version~ : Int32 = 1,
  migrate? : (Int32, @json.Json) -> @json.Json,
  serializer? : (@json.Json) -> String,
  deserializer? : (String) -> @json.Json?,
  opt_in_only~ : Bool = false,
) -> PersistOptions {
  { key, paths, version, migrate, serializer, deserializer, opt_in_only, }
}

///|
/// Optional host-supplied file backend for `json_file_persist_plugin` (keeps `ui_store_persist`
/// 100% pure MoonBit across all targets; falls back to `@ui_storage.pref_*` when unset).
pub(all) struct JsonFileBackend {
  read : (String) -> String?
  write : (String, String) -> Bool
  remove : (String) -> Bool
}

///|
let json_file_backend_ref : Ref[JsonFileBackend?] = Ref(None)

///|
/// Install a native/host file I/O backend for `json_file_persist_plugin`.
pub fn set_json_file_backend(backend : JsonFileBackend) -> Unit {
  json_file_backend_ref.val = Some(backend)
}

///|
/// Clear the custom `JsonFileBackend` (restoring the `@ui_storage` preferences fallback).
pub fn clear_json_file_backend() -> Unit {
  json_file_backend_ref.val = None
}

///|
fn default_serialize(j : @json.Json) -> String {
  j.stringify()
}

///|
fn default_deserialize(raw : String) -> @json.Json? {
  Some(@json.parse(raw)) catch {
    _ => None
  }
}

///|
fn wrap_envelope(version : Int32, data : @json.Json) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["version"] = ToJson::to_json(version)
  obj["data"] = data
  @json.Json::object(obj)
}

///|
fn unwrap_envelope(parsed : @json.Json) -> (Int32, @json.Json) {
  match parsed {
    Object(obj) =>
      match (obj.get("version"), obj.get("data")) {
        (Some(Number(v, ..)), Some(data)) => (v.to_int(), data)
        _ => (1, parsed)
      }
    _ => (1, parsed)
  }
}

///|
fn parse_csv_paths(raw : String) -> Array[String] {
  let out : Array[String] = []
  for part in raw.split(",") {
    let trimmed = part.trim().to_owned()
    if !trimmed.is_empty() {
      out.push(trimmed)
    }
  }
  out
}

///|
fn sanitize_sql_ident(name : String, fallback : String) -> String {
  if name.is_empty() {
    return fallback
  }
  for c in name {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_'
    if !ok {
      return fallback
    }
  }
  name
}

///|
/// Core factory: adapt any custom `PersistDriver` into a `@ui_store.StorePlugin` supporting
/// key overrides, field `paths` allowlists, schema `version` migration, and `opt_in_only` gating.
pub fn create_persist_plugin(
  driver : PersistDriver,
  options~ : PersistOptions = PersistOptions::default(),
) -> @ui_store.StorePlugin {
  let encode = match options.serializer {
    Some(f) => f
    None => default_serialize
  }
  let decode = match options.deserializer {
    Some(f) => f
    None => default_deserialize
  }
  {
    name: "persist:\{driver.name}",
    on_init: fn(ctx) {
      if options.opt_in_only {
        match (ctx.get_meta)("persist") {
          Some("true") => ()
          _ => return
        }
      }
      let storage_key = match options.key {
        Some(k) => k
        None =>
          match (ctx.get_meta)("persist_key") {
            Some(k) => k
            None => "store:\{ctx.store_id}"
          }
      }
      let effective_paths = match options.paths {
        Some(p) => Some(p)
        None =>
          match (ctx.get_meta)("persist_paths") {
            Some(csv) => Some(parse_csv_paths(csv))
            None => None
          }
      }
      if (driver.read)(storage_key) is Some(raw) {
        if decode(raw) is Some(parsed) {
          let (stored_version, stored_data) = unwrap_envelope(parsed)
          let final_data = if stored_version != options.version {
            match options.migrate {
              Some(migrate_fn) => {
                let migrated = migrate_fn(stored_version, stored_data)
                let _ = (driver.write)(
                  storage_key,
                  encode(wrap_envelope(options.version, migrated)),
                )
                migrated
              }
              None => stored_data
            }
          } else {
            stored_data
          }
          let _ = (ctx.hydrate)(final_data, effective_paths)
        }
      }
      let persist_now = fn() {
        let snap = (ctx.snapshot)(effective_paths)
        let _ = (driver.write)(
          storage_key,
          encode(wrap_envelope(options.version, snap)),
        )
      }
      (ctx.on_state_change)(fn(_field, _val) { persist_now() })
    },
    on_before_action: None,
    on_after_action: None,
    on_reset: None,
  }
}

///|
/// Built-in Preferences persistence plugin backed by `@ui_storage.pref_get/set/remove`.
pub fn preferences_persist_plugin(
  options~ : PersistOptions = PersistOptions::default(),
) -> @ui_store.StorePlugin {
  let driver : PersistDriver = {
    name: "preferences",
    read: fn(k) { @ui_storage.pref_get(k) },
    write: fn(k, v) { @ui_storage.pref_set(k, v) },
    remove: fn(k) { @ui_storage.pref_remove(k) },
  }
  create_persist_plugin(driver, options~)
}

///|
/// Built-in human-readable standalone JSON file persistence plugin (indented with 2 spaces).
/// Uses the installed `JsonFileBackend` when present, falling back cleanly to `@ui_storage.pref_*`
/// under `"file:<path>"` in headless/mock/non-native environments.
pub fn json_file_persist_plugin(
  path~ : String,
  options~ : PersistOptions = PersistOptions::default(),
) -> @ui_store.StorePlugin {
  let pretty_options : PersistOptions = {
    ..options,
    key: Some(path),
    serializer: match options.serializer {
      Some(s) => Some(s)
      None => Some(fn(j) { j.stringify(indent=2) })
    },
  }
  let driver : PersistDriver = {
    name: "json_file",
    read: fn(p) {
      match json_file_backend_ref.val {
        Some(b) => (b.read)(p)
        None => @ui_storage.pref_get("file:\{p}")
      }
    },
    write: fn(p, v) {
      match json_file_backend_ref.val {
        Some(b) => (b.write)(p, v)
        None => @ui_storage.pref_set("file:\{p}", v)
      }
    },
    remove: fn(p) {
      match json_file_backend_ref.val {
        Some(b) => (b.remove)(p)
        None => @ui_storage.pref_remove("file:\{p}")
      }
    },
  }
  create_persist_plugin(driver, options=pretty_options)
}

///|
/// Built-in OS Credential Manager / Keychain persistence plugin backed by
/// `@ui_storage.secure_get/set/delete`. Combine with `paths=["access_token", ...]` to isolate
/// secrets from plaintext preference stores.
pub fn secure_persist_plugin(
  service~ : String,
  options~ : PersistOptions = PersistOptions::default(),
) -> @ui_store.StorePlugin {
  let driver : PersistDriver = {
    name: "secure",
    read: fn(k) { @ui_storage.secure_get(service, k) },
    write: fn(k, v) { @ui_storage.secure_set(service, k, v) },
    remove: fn(k) { @ui_storage.secure_delete(service, k) },
  }
  create_persist_plugin(driver, options~)
}

///|
/// Built-in SQLite KV table persistence plugin backed by `@ui_storage.db_exec` / `db_query`.
/// Automatically runs `CREATE TABLE IF NOT EXISTS` and triggers `tables_affected=[table]` on writes
/// so reactive `ui_query` views stay synchronized.
pub fn sqlite_persist_plugin(
  table~ : String = "kaguya_store_kv",
  options~ : PersistOptions = PersistOptions::default(),
) -> @ui_store.StorePlugin {
  let safe_table = sanitize_sql_ident(table, "kaguya_store_kv")
  let create_sql = "CREATE TABLE IF NOT EXISTS \{safe_table} (store_key TEXT PRIMARY KEY, version INTEGER, payload TEXT)"
  let select_sql = "SELECT payload FROM \{safe_table} WHERE store_key = ?"
  let upsert_sql = "INSERT INTO \{safe_table} (store_key, version, payload) VALUES (?, ?, ?) ON CONFLICT(store_key) DO UPDATE SET version = excluded.version, payload = excluded.payload"
  let delete_sql = "DELETE FROM \{safe_table} WHERE store_key = ?"
  let initialized = Ref(false)
  let ensure_table = fn() {
    if !initialized.val {
      let _ = @ui_storage.db_exec(create_sql)
      initialized.val = true
    }
  }
  let driver : PersistDriver = {
    name: "sqlite",
    read: fn(k) {
      ensure_table()
      match
        @ui_storage.db_query(select_sql, params=[@ui_storage.DbValue::Text(k)]) {
        Ok(rows) =>
          if rows.length() > 0 && rows[0].length() > 0 {
            match rows[0][0] {
              @ui_storage.DbValue::Text(payload) => Some(payload)
              _ => None
            }
          } else {
            None
          }
        Err(_) => None
      }
    },
    write: fn(k, v) {
      ensure_table()
      let res = @ui_storage.db_exec(
        upsert_sql,
        params=[
          @ui_storage.DbValue::Text(k),
          @ui_storage.DbValue::Int(options.version.to_int64()),
          @ui_storage.DbValue::Text(v),
        ],
        tables_affected=[safe_table],
      )
      res is Ok(_)
    },
    remove: fn(k) {
      ensure_table()
      let res = @ui_storage.db_exec(
        delete_sql,
        params=[@ui_storage.DbValue::Text(k)],
        tables_affected=[safe_table],
      )
      res is Ok(_)
    },
  }
  create_persist_plugin(driver, options~)
}
