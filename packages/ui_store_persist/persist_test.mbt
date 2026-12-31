///|
priv struct AppSettings {
  theme : @ui_reactive.Signal[String]
  api_key : @ui_reactive.Signal[String]
  zoom : @ui_reactive.Signal[Int32]
}

///|
test "Phase 19.1: custom PersistDriver roundtrip hydrate and auto-save" {
  let backing : Map[String, String] = Map([])
  backing["store:custom_drv"] = "{\"version\":1,\"data\":{\"theme\":\"nord\",\"zoom\":125}}"
  let driver : @ui_store_persist.PersistDriver = {
    name: "memory",
    read: fn(k) { backing.get(k) },
    write: fn(k, v) {
      backing[k] = v
      true
    },
    remove: fn(k) {
      backing.remove(k)
      true
    },
  }
  let def = @ui_store.define_store(
    "custom_drv",
    plugins=[@ui_store_persist.create_persist_plugin(driver)],
    fn() {
      let theme = @ui_store.use_store_field("theme", "dark")
      let api_key = @ui_store.use_store_field("api_key", "")
      let zoom = @ui_store.use_store_field("zoom", 100)
      { theme, api_key, zoom, }
    },
  )
  let st = def.use_store()
  assert_eq(st.theme.peek(), "nord")
  assert_eq(st.zoom.peek(), 125)
  st.zoom.set(150)
  let saved = backing.get("store:custom_drv").unwrap()
  assert_true(saved.contains("\"zoom\":150"))
  def.reset()
}

///|
test "Phase 19.1: dual plugins isolate preferences and secure keychain fields" {
  let mock = @ui_storage.MockStorageBackend::new()
  mock.install()
  let def = @ui_store.define_store(
    "user_session",
    plugins=[
      @ui_store_persist.preferences_persist_plugin(
        options=@ui_store_persist.PersistOptions::default(paths=[
          "theme", "zoom",
        ]),
      ),
      @ui_store_persist.secure_persist_plugin(
        service="kaguya.app",
        options=@ui_store_persist.PersistOptions::default(paths=["api_key"]),
      ),
    ],
    fn() {
      let theme = @ui_store.use_store_field("theme", "dark")
      let api_key = @ui_store.use_store_field("api_key", "")
      let zoom = @ui_store.use_store_field("zoom", 100)
      { theme, api_key, zoom, }
    },
  )
  let st = def.use_store()
  st.theme.set("solarized")
  st.api_key.set("sk-secret-999")
  let pref_raw = mock.prefs.get("store:user_session").unwrap()
  assert_true(pref_raw.contains("solarized"))
  assert_eq(pref_raw.contains("sk-secret-999"), false)
  let sec_raw = mock.secrets.get("kaguya.app::store:user_session").unwrap()
  assert_true(sec_raw.contains("sk-secret-999"))
  assert_eq(sec_raw.contains("solarized"), false)

  // Reset and re-initialize from persisted storage
  def.reset()
  let st2 = def.use_store()
  assert_eq(st2.theme.peek(), "solarized")
  assert_eq(st2.api_key.peek(), "sk-secret-999")
  def.reset()
  @ui_storage.clear_storage_backend()
}

///|
test "Phase 19.1: schema version upgrade triggers migrate and writes back" {
  let mock = @ui_storage.MockStorageBackend::new()
  mock.prefs["store:migrated_cfg"] = "{\"version\":1,\"data\":{\"mode\":\"night\"}}"
  mock.install()
  let migrated_from = Ref(0)
  let def = @ui_store.define_store(
    "migrated_cfg",
    plugins=[
      @ui_store_persist.preferences_persist_plugin(
        options=@ui_store_persist.PersistOptions::default(version=2, migrate=fn(
          old_ver,
          old_json,
        ) {
          migrated_from.val = old_ver
          let out : Map[String, @json.Json] = Map([])
          match old_json {
            Object(obj) =>
              match obj.get("mode") {
                Some(String("night")) =>
                  out["theme"] = @json.Json::string("dark-v2")
                _ => out["theme"] = @json.Json::string("light-v2")
              }
            _ => ()
          }
          @json.Json::object(out)
        }),
      ),
    ],
    fn() {
      let theme = @ui_store.use_store_field("theme", "default")
      let api_key = @ui_store.use_store_field("api_key", "")
      let zoom = @ui_store.use_store_field("zoom", 100)
      { theme, api_key, zoom, }
    },
  )
  let st = def.use_store()
  assert_eq(migrated_from.val, 1)
  assert_eq(st.theme.peek(), "dark-v2")
  let persisted = mock.prefs.get("store:migrated_cfg").unwrap()
  assert_true(persisted.contains("\"version\":2"))
  assert_true(persisted.contains("\"dark-v2\""))
  def.reset()
  @ui_storage.clear_storage_backend()
}

///|
test "Phase 19.1: json_file_persist_plugin writes human-readable indented JSON" {
  let files : Map[String, String] = Map([])
  @ui_store_persist.set_json_file_backend({
    read: fn(p) { files.get(p) },
    write: fn(p, v) {
      files[p] = v
      true
    },
    remove: fn(p) {
      files.remove(p)
      true
    },
  })
  let def = @ui_store.define_store(
    "workspace_cfg",
    plugins=[@ui_store_persist.json_file_persist_plugin(path="workspace.json")],
    fn() {
      let theme = @ui_store.use_store_field("theme", "dark")
      let api_key = @ui_store.use_store_field("api_key", "")
      let zoom = @ui_store.use_store_field("zoom", 100)
      { theme, api_key, zoom, }
    },
  )
  let st = def.use_store()
  st.theme.set("mocha")
  let raw = files.get("workspace.json").unwrap()
  assert_true(raw.contains("\n"))
  assert_true(raw.contains("\"mocha\""))
  def.reset()
  @ui_store_persist.clear_json_file_backend()
}

///|
test "Phase 19.1: sqlite_persist_plugin creates table, hydrates, writes, and notifies table listeners" {
  let mock = @ui_storage.MockStorageBackend::new()
  mock.stub_query("SELECT payload FROM app_kv WHERE store_key = ?", [
    [
      @ui_storage.DbValue::Text(
        "{\"version\":1,\"data\":{\"theme\":\"dracula\",\"zoom\":110}}",
      ),
    ],
  ])
  mock.install()
  let invalidated = Ref(0)
  let (_, listener_scope) = @ui_reactive.with_scope(fn() {
    @ui_storage.on_table_changed("app_kv", fn() { invalidated.val += 1 })
  })
  let def = @ui_store.define_store(
    "sqlite_store",
    plugins=[@ui_store_persist.sqlite_persist_plugin(table="app_kv")],
    fn() {
      let theme = @ui_store.use_store_field("theme", "light")
      let api_key = @ui_store.use_store_field("api_key", "")
      let zoom = @ui_store.use_store_field("zoom", 100)
      { theme, api_key, zoom, }
    },
  )
  let st = def.use_store()
  assert_eq(st.theme.peek(), "dracula")
  assert_eq(st.zoom.peek(), 110)
  assert_true(mock.exec_log[0].contains("CREATE TABLE IF NOT EXISTS app_kv"))

  st.zoom.set(130)
  assert_eq(invalidated.val, 1)
  assert_true(
    mock.exec_log[mock.exec_log.length() - 1].contains("INSERT INTO app_kv"),
  )
  listener_scope.dispose()
  def.reset()
  @ui_storage.clear_storage_backend()
}

///|
test "Phase 19.1: opt_in_only global persist plugin respects set_store_meta" {
  let mock = @ui_storage.MockStorageBackend::new()
  mock.install()
  @ui_store.clear_store_plugins()
  @ui_store.register_store_plugin(
    @ui_store_persist.preferences_persist_plugin(
      options=@ui_store_persist.PersistOptions::default(opt_in_only=true),
    ),
  )
  let ephemeral_def = @ui_store.define_store("ephemeral_store", fn() {
    @ui_store.use_store_field("val", 1)
  })
  let persisted_def = @ui_store.define_store("persisted_store", fn() {
    @ui_store.set_store_meta("persist", "true")
    @ui_store.use_store_field("val", 1)
  })
  let e = ephemeral_def.use_store()
  let p = persisted_def.use_store()
  e.set(2)
  p.set(3)
  assert_eq(mock.prefs.contains("store:ephemeral_store"), false)
  assert_eq(mock.prefs.contains("store:persisted_store"), true)
  ephemeral_def.reset()
  persisted_def.reset()
  @ui_store.clear_store_plugins()
  @ui_storage.clear_storage_backend()
}
