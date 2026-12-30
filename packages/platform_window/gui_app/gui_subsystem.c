#include <stdint.h>

#if defined(_WIN32) && defined(_MSC_VER)
#pragma comment(linker, "/SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup")
#endif

int32_t kaguya_gui_subsystem_anchor(void) {
  return 1;
}
