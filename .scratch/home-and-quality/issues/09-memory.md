# 09: Memory falls as low as possible after the last window closes

**What to build:** Closing an Editor frees its source, preview, quick-copy output and background proxy. The last closed screenshot is written to disk with its edit state and released from memory; Reopen reads it back. Home releases thumbnails on close. The app stays in the menu bar with no idle CPU. A measurement script records resident memory and CPU in four states (fresh launch to Home; after opening and closing three Editors; after closing Home; after 60 s idle), run on the old main build and on this branch, with results added to the performance notes.

**Blocked by:** 08.

**Status:** ready-for-agent

- [x] Editor close releases all image buffers (in-app check)
- [x] Closed screenshot store on disk: write, read back, replace (Core tests)
- [x] Reopen closed screenshot still works
- [x] Measurement script committed; before and after numbers in performance notes
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
