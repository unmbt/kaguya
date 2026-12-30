///|
extern "c" fn c_gui_subsystem_anchor() -> Int32 = "kaguya_gui_subsystem_anchor"

///|
/// Opt a Windows native GUI executable into `/SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup`
/// so launching or double-clicking the `.exe` never opens a black console window.
/// Compiles cleanly as a no-op on Linux and macOS, while keeping `moon test`
/// console executables unaffected.
pub fn enable_windows_gui_subsystem() -> Unit {
  let _ = c_gui_subsystem_anchor()
}
