///|
extern "js" fn js_shared_dsl_runtime(init_rt : DslRuntime) -> DslRuntime =
  #|(initRt) => {
  #|  if (!globalThis.__kaguya_dsl_runtime) {
  #|    globalThis.__kaguya_dsl_runtime = initRt;
  #|  }
  #|  return globalThis.__kaguya_dsl_runtime;
  #|}

///|
fn dsl_shared_runtime(init_rt : DslRuntime) -> DslRuntime {
  js_shared_dsl_runtime(init_rt)
}

///|
extern "js" fn js_is_hmr_patch_mode() -> Bool =
  #|() => globalThis.__kaguya_hmr_is_patch === true

///|
extern "js" fn js_install_hmr_apply_hook(apply_fn : () -> Int32) -> Unit =
  #|(applyFn) => {
  #|  globalThis.__kaguya_hmr_apply = () => applyFn() | 0;
  #|}

///|
extern "js" fn js_clear_hmr_slots() -> Unit =
  #|() => {
  #|  globalThis.__kaguya_hmr_slots = Object.create(null);
  #|}

///|
/// Return true when executing inside a Dev V8 ESM hot-reload patch module.
pub fn is_hmr_patch_mode() -> Bool {
  js_is_hmr_patch_mode()
}

///|
/// Expose `globalThis.__kaguya_hmr_apply()` so V8 ESM HMR patches commit only changed
/// component subtrees and flush the resulting binary delta batch in a single transaction.
pub fn install_hmr_apply_hook() -> Unit {
  js_install_hmr_apply_hook(fn() {
    let swapped = hmr_apply_updates()
    let _ = @ui_protocol.flush_frame()
    swapped
  })
}

///|
fn clear_shared_hmr_slots() -> Unit {
  js_clear_hmr_slots()
}
