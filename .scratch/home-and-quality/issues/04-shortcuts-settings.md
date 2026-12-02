# 04: Shortcuts section in Settings

**What to build:** Settings gains a Shortcuts section. The two **Global shortcuts** sit at the top (moved out of General, same storage and recorder). Below, each remappable **Editor shortcut** (tools, copy, save) has a recorder. Choosing a key another action uses names that action and offers Swap or Cancel; fixed macOS keys are refused. One Restore defaults button resets all shortcuts. Editor tooltips and menus show the current keys.

**Blocked by:** 01.

**Status:** ready-for-agent

- [ ] Shortcuts section lists global then Editor shortcuts
- [ ] Clash shows which action and offers Swap or Cancel; Cancel keeps the old binding
- [ ] Fixed keys cannot be assigned
- [ ] Restore defaults resets global and Editor shortcuts
- [ ] Remaps persist across relaunch and take effect in open Editors
- [ ] Tooltips reflect current keys
- [ ] In-app checks cover rows present, clash swap, restore defaults
- [ ] scripts/check.sh passes
