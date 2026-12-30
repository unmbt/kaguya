///|
test "Phase 14B: ui_storage Preferences, use_persisted_state, SecureStore, and reactive LocalDb table bus" {
  let mock = @ui_storage.MockStorageBackend::new()
  mock.install()
  assert_eq(@ui_storage.active_storage_backend(), "mock")

  // 1) use_persisted_state syncs writes back to Preferences and restores on remount
  let (initial_val, scope1) = @ui_reactive.with_scope(fn() {
    let theme = @ui_storage.use_persisted_state("theme_pref", "system")
    let v0 = theme.peek()
    theme.set("dark")
    v0
  })
  assert_eq(initial_val, "system")
  scope1.dispose()
  assert_eq(@ui_storage.pref_get("theme_pref"), Some("\"dark\""))

  // Remount reads persisted value automatically
  let (restored_val, scope2) = @ui_reactive.with_scope(fn() {
    let theme = @ui_storage.use_persisted_state("theme_pref", "system")
    theme.peek()
  })
  assert_eq(restored_val, "dark")
  scope2.dispose()

  // 2) SecureStore (Keychain / CredMan contract)
  assert_eq(
    @ui_storage.secure_set("kaguya.ai", "api_key", "sk-secret-123"),
    true,
  )
  assert_eq(
    @ui_storage.secure_get("kaguya.ai", "api_key"),
    Some("sk-secret-123"),
  )
  assert_eq(@ui_storage.secure_delete("kaguya.ai", "api_key"), true)
  assert_eq(@ui_storage.secure_get("kaguya.ai", "api_key"), None)

  // 3) LocalDb + reactive table invalidation bus
  let invalidations = Ref(0)
  let (_, db_scope) = @ui_reactive.with_scope(fn() {
    @ui_storage.on_table_changed("notes", fn() {
      invalidations.val = invalidations.val + 1
    })
  })
  assert_eq(
    @ui_storage.db_exec(
      "INSERT INTO notes(title) VALUES (?)",
      params=[@ui_storage.DbValue::Text("Hello")],
      tables_affected=["notes"],
    ),
    Ok(1),
  )
  assert_eq(invalidations.val, 1)
  db_scope.dispose()
  let _ = @ui_storage.db_exec("DELETE FROM notes", tables_affected=["notes"])
  // Unsubscribed on scope dispose
  assert_eq(invalidations.val, 1)

  @ui_storage.clear_storage_backend()
}
