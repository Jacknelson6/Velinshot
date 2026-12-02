# 01: Editor shortcuts come from one shortcut map, with 1 for arrow and 2 for text

**What to build:** Every **Editor shortcut** is resolved through a single shortcut map instead of literal key matching. Behaviour is unchanged for existing keys, and two new default bindings appear: pressing 1 picks the arrow tool and 2 picks the text tool. The map knows the fixed macOS keys (undo, redo, open, paste, zoom, Esc, Delete, Tab, ⌘1 to ⌘3), detects clashes, swaps, resets to defaults, and persists only what differs from the defaults. Nothing user-facing for remapping yet (ticket 04).

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [x] Core shortcut map model: defaults, fixed keys, lookup by key event, clash detection returning the clashing action, swap, reset, Codable round trip storing only overrides
- [x] Core tests cover every item above
- [x] Editor key handling asks the map which action a key means; fixed keys still handled first
- [x] 1 selects arrow, 2 selects text; A and T still work; ⌘1 to ⌘3 still switch inspector sections
- [x] In-app check: pressing 1 and 2 in an Editor selects arrow and text
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
