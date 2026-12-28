name = "unmbt/kaguya-dev-host-v8"

version = "0.1.0"

readme = "README.md"

repository = "https://github.com/unmbt/kaguya"

license = "MIT"

keywords = [ "gui", "hmr", "v8", "native", "kaguya" ]

description = "Development-only native V8 HMR host bridge for unmbt/kaguya via zero-copy V8Buffer command streaming."

preferred_target = "native"

supported_targets = "-all+native"

import {
  "unmbt/kaguya@0.1.0",
  "unmbt/v8@0.1.0",
}
