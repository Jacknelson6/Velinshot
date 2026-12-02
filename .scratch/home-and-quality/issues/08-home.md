# 08: Home window with Recent screenshots, white surfaces

**What to build:** **Home** replaces the welcome window and the History window. Capture (showing the capture shortcut), Open and Paste across the top; Settings in a corner; **Recent screenshots** as a thumbnail grid, newest first, live-updating. Click opens in the Editor with edits; right-click offers Copy, Show in Finder, Delete. History off shows actions and a one-line hint; empty history shows an empty state. Opens at launch (setting renamed Show Home at launch, value carried over), on Dock click, and from an Open Velinshot menu-bar item. The shortcut-failure warning stays visible. Keep history and Clear history move to Settings. The studio surface is white in light mode and stays dark in dark mode, which covers Home and the Editor background.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [x] Home window with actions, grid, empty and history-off states
- [x] Opens at launch, Dock click, menu-bar item; setting migrated
- [x] Right-click actions work; grid updates on new capture
- [x] History window removed; its controls live in Settings
- [x] Studio surface white in light, dark unchanged
- [x] Thumbnails generated lazily and released when Home closes
- [x] In-app checks for Home states; snapshot regenerated
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
