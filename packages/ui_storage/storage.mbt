///|
/// Dynamic SQL parameter / column value for `LocalDb`.
#derive(Eq, Debug)
pub(all) enum DbValue {
  Null
  Int(Int64)
  Float(Double)
  Text(String)
  Blob(Bytes)
}

///|
/// Pluggable storage backend unifying Preferences, SecureStore (Keychain), and LocalDb (SQLite WAL).
pub(all) struct StorageBackend {
  name : String
  pref_get : (String) -> String?
  pref_set : (String, String) -> Bool
  pref_remove : (String) -> Bool
  pref_keys : () -> Array[String]
  secure_get : (String, String) -> String?
  secure_set : (String, String, String) -> Bool
  secure_delete : (String, String) -> Bool
  db_exec : (String, Array[DbValue]) -> Result[Int32, String]
  db_query : (String, Array[DbValue]) -> Result[Array[Array[DbValue]], String]
}

///|
priv struct StorageRuntime {
  mut backend : StorageBackend?
  table_listeners : Map[String, Array[(UInt32, () -> Unit)]]
  mut next_listener_id : UInt32
}

///|
let storage_runtime : StorageRuntime = {
  backend: None,
  table_listeners: {},
  next_listener_id: 1U,
}

///|
/// Install the active `StorageBackend` (Native OS, Dev V8 host bridge, or `MockStorageBackend`).
pub fn set_storage_backend(backend : StorageBackend) -> Unit {
  storage_runtime.backend = Some(backend)
}

///|
/// Clear the active `StorageBackend`.
pub fn clear_storage_backend() -> Unit {
  storage_runtime.backend = None
}

///|
/// Return the name of the active storage backend, or `"none"`.
pub fn active_storage_backend() -> String {
  match storage_runtime.backend {
    Some(b) => b.name
    None => "none"
  }
}

///|
/// Read a preference value by `key`.
pub fn pref_get(key : String) -> String? {
  match storage_runtime.backend {
    Some(b) => (b.pref_get)(key)
    None => None
  }
}

///|
/// Atomically write a preference value by `key`.
pub fn pref_set(key : String, value : String) -> Bool {
  match storage_runtime.backend {
    Some(b) => (b.pref_set)(key, value)
    None => false
  }
}

///|
/// Remove a preference entry by `key`.
pub fn pref_remove(key : String) -> Bool {
  match storage_runtime.backend {
    Some(b) => (b.pref_remove)(key)
    None => false
  }
}

///|
/// List all stored preference keys.
pub fn pref_keys() -> Array[String] {
  match storage_runtime.backend {
    Some(b) => (b.pref_keys)()
    None => []
  }
}

///|
/// Reactive persisted state hook: loads JSON from `Preferences` on mount (falling back to `initial`),
/// retains HMR state via `use_state`, and automatically syncs every mutation back to disk via `use_watch`.
pub fn[T : Eq + ToJson + @json.FromJson] use_persisted_state(
  key : String,
  initial : T,
) -> @ui_reactive.Signal[T] {
  let restored : T = match pref_get(key) {
    Some(raw) =>
      try {
        let parsed = @json.parse(raw)
        @json.from_json(parsed)
      } catch {
        _ => initial
      }
    None => initial
  }
  let sig = @ui_reactive.use_state("pref:\{key}", restored)
  let _ = @ui_reactive.use_watch(fn() { sig.get() }, fn(next, _prev) {
    let _ = pref_set(key, ToJson::to_json(next).stringify())
  })
  sig
}

///|
/// Read a secret from the OS credential store (Windows Credential Manager / macOS Keychain / Linux libsecret).
pub fn secure_get(service : String, account : String) -> String? {
  match storage_runtime.backend {
    Some(b) => (b.secure_get)(service, account)
    None => None
  }
}

///|
/// Store a secret in the OS credential store (never plaintext JSON).
pub fn secure_set(service : String, account : String, secret : String) -> Bool {
  match storage_runtime.backend {
    Some(b) => (b.secure_set)(service, account, secret)
    None => false
  }
}

///|
/// Delete a secret from the OS credential store.
pub fn secure_delete(service : String, account : String) -> Bool {
  match storage_runtime.backend {
    Some(b) => (b.secure_delete)(service, account)
    None => false
  }
}

///|
/// Subscribe to reactive table invalidations for `table` (automatically unsubscribes on `ReactiveScope` dispose).
pub fn on_table_changed(table : String, cb : () -> Unit) -> Unit {
  let id = storage_runtime.next_listener_id
  storage_runtime.next_listener_id = id + 1U
  match storage_runtime.table_listeners.get(table) {
    Some(list) => list.push((id, cb))
    None => storage_runtime.table_listeners[table] = [(id, cb)]
  }
  @ui_reactive.on_cleanup(fn() {
    if storage_runtime.table_listeners.get(table) is Some(list) {
      let kept : Array[(UInt32, () -> Unit)] = []
      for item in list {
        if item.0 != id {
          kept.push(item)
        }
      }
      storage_runtime.table_listeners[table] = kept
    }
  })
}

///|
/// Broadcast a table mutation event so reactive queries (e.g. `ui_query`) invalidate automatically.
pub fn notify_table_changed(table : String) -> Unit {
  if storage_runtime.table_listeners.get(table) is Some(list) {
    let snapshot = list.copy()
    for item in snapshot {
      (item.1)()
    }
  }
}

///|
/// Execute a write SQL statement against `LocalDb`, automatically notifying `tables_affected` on success.
pub fn db_exec(
  sql : String,
  params~ : Array[DbValue] = [],
  tables_affected~ : Array[String] = [],
) -> Result[Int32, String] {
  match storage_runtime.backend {
    None => Err("No StorageBackend installed")
    Some(b) => {
      let res = (b.db_exec)(sql, params)
      if res is Ok(_) {
        for tbl in tables_affected {
          notify_table_changed(tbl)
        }
      }
      res
    }
  }
}

///|
/// Execute a read SQL query against `LocalDb`.
pub fn db_query(
  sql : String,
  params~ : Array[DbValue] = [],
) -> Result[Array[Array[DbValue]], String] {
  match storage_runtime.backend {
    None => Err("No StorageBackend installed")
    Some(b) => (b.db_query)(sql, params)
  }
}

///|
/// Deterministic in-memory storage backend for Headless / CI tests.
pub struct MockStorageBackend {
  prefs : Map[String, String]
  secrets : Map[String, String]
  exec_log : Array[String]
  query_stubs : Map[String, Array[Array[DbValue]]]
}

///|
/// Create a fresh `MockStorageBackend`.
pub fn MockStorageBackend::new() -> MockStorageBackend {
  { prefs: {}, secrets: {}, exec_log: [], query_stubs: {}, }
}

///|
/// Register canned query rows for a given SQL string in `MockStorageBackend`.
pub fn MockStorageBackend::stub_query(
  self : MockStorageBackend,
  sql : String,
  rows : Array[Array[DbValue]],
) -> Unit {
  self.query_stubs[sql] = rows
}

///|
/// Install this mock backend as the active global `StorageBackend`.
pub fn MockStorageBackend::install(self : MockStorageBackend) -> Unit {
  set_storage_backend({
    name: "mock",
    pref_get: fn(k) { self.prefs.get(k) },
    pref_set: fn(k, v) {
      self.prefs[k] = v
      true
    },
    pref_remove: fn(k) {
      let existed = self.prefs.contains(k)
      self.prefs.remove(k)
      existed
    },
    pref_keys: fn() {
      let out : Array[String] = []
      self.prefs.each(fn(k, _) { out.push(k) })
      out
    },
    secure_get: fn(svc, acc) { self.secrets.get("\{svc}::\{acc}") },
    secure_set: fn(svc, acc, sec) {
      self.secrets["\{svc}::\{acc}"] = sec
      true
    },
    secure_delete: fn(svc, acc) {
      let key = "\{svc}::\{acc}"
      let existed = self.secrets.contains(key)
      self.secrets.remove(key)
      existed
    },
    db_exec: fn(sql, _params) {
      self.exec_log.push(sql)
      Ok(1)
    },
    db_query: fn(sql, _params) {
      match self.query_stubs.get(sql) {
        Some(rows) => Ok(rows)
        None => Ok([])
      }
    },
  })
}
