# 01: Editor shortcuts come from one shortcut map, with 1 for arrow and 2 for text

**What to build:** Every **Editor shortcut** is resolved through a single shortcut map instead of literal key matching. Behaviour is unchanged for existing keys, and two new default bindings appear: pressing 1 picks the arrow tool and 2 picks the text tool. The map knows the fixed macOS keys (undo, redo, open, paste, zoom, Esc, Delete, Tab, ⌘1 to ⌘3), detects clashes, swaps, resets to defaults, and persists only what differs from the defaults. Nothing user-facing for remapping yet (ticket 04).

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Core shortcut map model: defaults, fixed keys, lookup by key event, clash detection returning the clashing action, swap, reset, Codable round trip storing only overrides
- [ ] Core tests cover every item above
- [ ] Editor key handling asks the map which action a key means; fixed keys still handled first
- [ ] 1 selects arrow, 2 selects text; A and T still work; ⌘1 to ⌘3 still switch inspector sections
- [ ] In-app check: pressing 1 and 2 in an Editor selects arrow and text
- [ ] scripts/check.sh passes
