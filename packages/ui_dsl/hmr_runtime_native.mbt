///|
fn dsl_shared_runtime(init_rt : DslRuntime) -> DslRuntime {
  init_rt
}

///|
/// Return true when executing inside a Dev V8 ESM hot-reload patch module
/// (so guest entry points skip re-mounting from scratch and only apply component diffs).
pub fn is_hmr_patch_mode() -> Bool {
  false
}

///|
/// Register the JS global `__kaguya_hmr_apply` hook (no-op on Native/Wasm).
pub fn install_hmr_apply_hook() -> Unit {
  ()
}

///|
fn clear_shared_hmr_slots() -> Unit {
  ()
}
