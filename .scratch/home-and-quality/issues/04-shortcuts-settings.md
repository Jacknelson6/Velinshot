# 04: Shortcuts section in Settings

**What to build:** Settings gains a Shortcuts section. The two **Global shortcuts** sit at the top (moved out of General, same storage and recorder). Below, each remappable **Editor shortcut** (tools, copy, save) has a recorder. Choosing a key another action uses names that action and offers Swap or Cancel; fixed macOS keys are refused. One Restore defaults button resets all shortcuts. Editor tooltips and menus show the current keys.

**Blocked by:** 01.

**Status:** ready-for-agent

- [x] Shortcuts section lists global then Editor shortcuts
- [x] Clash shows which action and offers Swap or Cancel; Cancel keeps the old binding
- [x] Fixed keys cannot be assigned
- [x] Restore defaults resets global and Editor shortcuts
- [x] Remaps persist across relaunch and take effect in open Editors
- [x] Tooltips reflect current keys
- [x] In-app checks cover rows present, clash swap, restore defaults
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
