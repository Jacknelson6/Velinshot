# Spec: Home, Editor shortcuts, sharper screenshots, lighter footprint

Status: ready-for-agent
Platform: macOS. The only Windows change is the arrow and text drawing (see Out of Scope).
Vocabulary: see `GLOSSARY.md` (Home, Recent screenshots, Global shortcut, Editor shortcut, Editor, Balance, Size step).

## Problem Statement

Velinshot works, but five things get in my way.

- **No real Home.** Opening the app shows a small welcome splash. My past captures live in a separate History table that I have to dig out of a menu.
- **Fixed Editor keys.** Only the two Global shortcuts can be changed. Every Editor shortcut is fixed, so I can't put the tools on the keys my hands already know.
- **Soft screenshots.** Some screenshots come out soft:
  - saved files are JPEG by default, which blurs text;
  - pasted images arrive at double size and get shrunk by the app I paste into;
  - a selection across a Retina and a non-Retina monitor is enlarged roughly.
- **Weak markup.** The arrow is a thin line with an open "V" head and text is plain. Neither looks as clear or polished as the bold, outlined markup I see in other tools. Changing their size takes trips to the inspector.
- **Margins and memory.** Screenshots are not reliably centred: Balance only trims margins conservatively. And the app sits at about 72 MiB in the menu bar even with nothing open.

## Solution

- **Home:** one window to land on. Capture, Open and Paste sit across the top, and Recent screenshots appear as a thumbnail grid below. It is white in light mode and stays dark in dark mode, and it replaces both the welcome splash and the History window.
- **Shortcuts:** a single Shortcuts section in Settings holds both Global shortcuts and the remappable Editor shortcuts. Clashes are handled with a swap offer, and one button restores the defaults.
- **Sharper output:**
  - PNG becomes the default save format.
  - Copied images carry their true on-screen size.
  - Selections across monitors keep Retina size, with smooth enlarging and no seam.
- **Markup:** arrow and text get a bold new look: filled red with a white outline and a soft shadow. Press 1 for the arrow and 2 for text. Pressing the key again steps through three sizes.
- **Balance:** every screenshot is trimmed of flat-colour margins and centred with equal padding.
- **Footprint:** when the last window closes, the app frees every image and window and stays in the menu bar, using as little memory as it can, so the capture shortcut still works.
- **Icon:** the app icon follows macOS appearance (light, dark, tinted, clear).

## User Stories

### Home

1. As a user, I want Home to open when I launch Velinshot, so that I always land in the same place.
2. As a user, I want Home to open when I click the Dock icon, so that I can get back to it at any time.
3. As a user, I want an "Open Velinshot" item in the menu bar menu that brings up Home, so that I can reach it while the app is menu-bar only.
4. As a user, I want a Capture button on Home that shows my capture Global shortcut, so that I learn the shortcut while using the button.
5. As a user, I want an Open button on Home, so that I can edit an existing image file.
6. As a user, I want a Paste button on Home, so that I can edit an image already on my clipboard.
7. As a user, I want my Recent screenshots shown as a thumbnail grid on Home, newest first, so that I can find a recent capture by sight.
8. As a user, I want clicking a Recent screenshot to open it in the Editor with its earlier edits intact, so that I can keep working on it.
9. As a user, I want to right-click a Recent screenshot to Copy, Show in Finder or Delete it, so that I can act on it without opening it.
10. As a user, I want Home to show only the actions and a one-line hint when history is off, so that the window still makes sense.
11. As a user, I want Home to show a friendly empty state when history is on but I have no captures yet, so that I know captures will appear there.
12. As a user, I want a Settings button on Home, so that I can change preferences from the window I land on.
13. As a user, I want Home's background white in light mode, so that it feels clean.
14. As a user, I want Home to stay dark in dark mode, so that it doesn't flash white at night.
15. As a user, I want the separate History window gone, so that there is one place for my captures.
16. As a user, I want "Clear history" and "Keep history" moved to Settings, so that the controls still exist once History is gone.
17. As a user, I want a "Show Home at launch" setting in place of the old welcome setting, so that I can launch straight into the menu bar if I prefer.
18. As a user, I want Home to keep showing a visible warning when my capture shortcut failed to register, so that I know why ⌘4 does nothing.
19. As a user, I want Home to resize gracefully, with the grid reflowing, so that it works on small and large screens.
20. As a user, I want the Recent screenshots grid to update when I capture something new while Home is open, so that it is never stale.

### Editor background

21. As a user, I want the Editor area behind my screenshot to be white in light mode instead of gray, so that I judge the framing against a neutral background.
22. As a user, I want that area to stay dark in dark mode, so that the Editor matches the system.

### Shortcuts

23. As a user, I want a Shortcuts section in Settings, so that every shortcut lives in one place.
24. As a user, I want the two Global shortcuts (capture and quick copy) at the top of that section, so that the most important ones are first.
25. As a user, I want to remap the key for each Editor tool, so that the tools sit where my hands expect.
26. As a user, I want to remap the Editor copy and save shortcuts, so that they match my habits.
27. As a user, I want standard macOS keys (undo, redo, open, paste, zoom, Esc, Delete, Tab) to be fixed and not offered for remapping, so that I can't break basic behaviour.
28. As a user, I want to be stopped from assigning a fixed macOS key to a tool, so that I don't create a dead key.
29. As a user, when I pick a key another Editor shortcut already uses, I want to be told which one and offered a swap, so that nothing is silently overridden.
30. As a user, I want to decline the swap and keep my old setting, so that a mis-press costs nothing.
31. As a user, I want one "Restore defaults" button for all shortcuts, so that I can undo a messy setup.
32. As a user, I want my remapped shortcuts kept after quitting and updating the app, so that I set them once.
33. As a user, I want the Editor's tool tooltips and menus to show my remapped keys, so that the hints stay true.
34. As a user, I want 1 to select the arrow tool and 2 to select the text tool by default, so that the most-used markup is one key away.
35. As a user, I want the existing letter keys for arrow and text to keep working alongside 1 and 2, so that my old habits still work.
36. As a user, I want ⌘1 to ⌘3 to keep switching inspector sections, so that the new number keys don't take them over.
37. As a user, I want global shortcut recording to keep pausing the live shortcuts while I record, so that pressing the current combo doesn't trigger a capture.

### Arrow and text style

38. As a user, I want the arrow drawn as one filled, tapered shape with a solid head, so that it reads clearly at a glance.
39. As a user, I want the arrow to have a white outline, so that it stands out on dark and light content alike.
40. As a user, I want the arrow to have a soft drop shadow, so that it lifts off the screenshot.
41. As a user, I want the arrow red by default, so that it draws attention without setup.
42. As a user, I want choosing a colour to change the arrow's fill while the outline stays white, so that it keeps its contrast.
43. As a user, I want text drawn heavy and bold with a white outline and soft shadow, so that it is readable on any background.
44. As a user, I want text red by default, with colour changing the fill only, so that it matches the arrow.
45. As a user, I want a dashed box around text while I edit or select it, so that I can see its bounds.
46. As a user, I want that dashed box never to appear in copied or saved images, so that my output stays clean.
47. As a user, I want the new style to look the same in the Editor preview and in the exported image, so that what I see is what I get.
48. As a user, I want older screenshots reopened from Recent screenshots to redraw their arrows and text in the new style, so that everything looks consistent.
49. As a user on Windows, I want arrows and text to look the same as on Mac, so that the two versions don't drift.

### Size steps

50. As a user, I want pressing 1 while the arrow tool is active to step the size Small, Medium, Large and back to Small, so that I can resize without the inspector.
51. As a user, I want pressing 2 while the text tool is active to step text through the same three sizes, so that text works the same way.
52. As a user, I want the step to resize the selected arrow or text when one is selected, so that I can fix an existing annotation.
53. As a user, I want the step to set the size of the next arrow or text when nothing is selected, so that I can choose before drawing.
54. As a user, I want a small on-screen label showing the new size each time I press, so that I know which size I am on.
55. As a user, I want pressing the remapped key for a tool to step its size the same way, so that remapping doesn't lose the feature.
56. As a user, I want a size step to be undoable like any other edit, so that I can back out of it.

### Balance

57. As a user, I want every new capture trimmed of flat-colour margins on each side, so that content isn't pushed off-centre by uneven bars.
58. As a user, I want the content then centred with equal padding on all four sides, so that every screenshot looks deliberate.
59. As a user, I want Balance never to cut into real content, only solid-colour bands, so that I never lose information.
60. As a user, I want a window capture's own shadow treated as margin, so that window shots centre correctly.
61. As a user, I want Balance on by default for captures and opened images, so that I get it without thinking.
62. As a user, I want a manual crop to keep turning Balance off, so that my own crop is respected.
63. As a user, I want to turn Balance back on from the Frame section, so that I can return to the automatic result.

### Screenshot quality

64. As a user, I want saved screenshots to default to PNG, so that text stays sharp.
65. As an existing user, I want the switch to PNG applied to my install too, so that I get sharper files without finding the setting.
66. As a user, I want JPEG still available in Settings with its quality slider, so that I can choose smaller files when I need them.
67. As a user, I want a copied screenshot to tell other apps its true on-screen size while carrying every Retina pixel, so that it pastes at the right size and stays sharp.
68. As a user, I want a selection across a Retina and a non-Retina monitor saved at Retina size, so that the Retina part stays sharp.
69. As a user, I want the non-Retina part of such a selection enlarged with high-quality smoothing, so that it looks as good as it can.
70. As a user, I want no 1px seam or offset where two monitors meet in a selection, so that the image is continuous.
71. As a user, I want a selection on a single display captured at exactly its native pixels, as today, so that nothing regresses.

### Memory and CPU

72. As a user, I want every Editor's images freed when I close it, so that memory drops back down.
73. As a user, I want the "Reopen closed screenshot" feature kept, with the closed screenshot held on disk instead of in memory, so that I keep the safety net without the cost.
74. As a user, I want Home's thumbnails released when Home closes, so that an unused window costs nothing.
75. As a user, I want the app to stay in the menu bar after the last window closes, so that my capture shortcut keeps working.
76. As a user, I want the idle app to use no CPU, so that it never drains my battery.
77. As a user, I want idle memory after the last window closes measured before and after this work and reported honestly, so that I know what actually improved.

### Icon

78. As a user, I want the app icon to have light, dark, tinted and clear variants that follow my macOS appearance, so that it fits my desktop.
79. As the owner, I want to approve the icon variants before release, so that the brand stays mine.

### Release

80. As the owner, I want all of this shipped as one release after I've tested it, so that users get one coherent update and I trigger one release build.

## Implementation Decisions

### Home
- A new Home window controller replaces the inline welcome window and the History window.
- It uses the existing history persistence (entries, thumbnails, limits) unchanged; only the presentation moves.
- Thumbnails are generated lazily per visible cell and dropped when Home closes; there is no long-lived thumbnail cache.
- The welcome setting is renamed "Show Home at launch". Its stored value carries over so existing preferences are respected.
- Home listens for new history entries so the grid updates live.
- The "Keep history" toggle and "Clear history" move into Settings.

### Surfaces
- The studio surface colour becomes white in the light appearance and keeps its current dark value in the dark appearance.
- This one change covers both Home and the Editor background.

### Shortcuts
- A new **shortcut map** model lives in Core. It covers the remappable Editor shortcut actions, their default keys and the set of fixed macOS keys. It also handles conflict detection (returning the clashing action) and swap, reset to defaults, and Codable persistence.
- The model stores only what differs from the defaults, so new defaults in future versions reach users who never remapped.
- Defaults:
  - existing tool letters;
  - 1 for arrow and 2 for text, as additional bindings;
  - copy C and ⌘C, save S and ⌘S.
- Editor key handling stops matching literal characters and asks the shortcut map which action a key event means. Fixed keys stay handled first.
- Global shortcuts keep their existing storage and recorder. The Settings UI simply moves them into the new Shortcuts section.
- The Shortcuts section reuses the existing shortcut recorder control for each row. The recorder shows the clash and offers swap or cancel.

### Arrow and text rendering
- **Arrow:** the renderer draws it as a single filled path: a tapered shaft widening into a solid triangular head, with rounded tail ends. A white outline stroke and a soft drop shadow are drawn beneath the fill.
- **Proportions:** head length, head width and shaft taper scale from the annotation's width. The three Size steps map to fixed widths.
- **Text:** drawn in a heavy system weight with a white outline stroke under the fill and the same soft shadow. The Size steps map to fixed font sizes.
- **Defaults and colour:** the default annotation colour becomes red. The colour well changes the fill only; the outline is always white.
- **Old documents:** stored edit states need no schema change. Existing arrow and text annotations simply render in the new style.
- **Selection box:** the dashed text box is Editor chrome drawn by the canvas view, never by the shared renderer, so it can't reach exports.
- **Windows:** the Windows renderer receives the same arrow and text drawing so parity holds.

### Size steps
- The Editor keeps a current Size step per tool (arrow, text). Pressing the active tool's key again advances it, wrapping around.
- If an annotation of that tool is selected, the step resizes it through the normal undoable edit path. Otherwise it sets the size for the next annotation.
- A transient size label appears near the cursor or the selection.

### Balance
- The existing Balance trim moves from a conservative trim to a full trim of every uniform-colour band on each edge, using the existing edge-band analysis.
- Trimming stops at the first row or column that isn't uniform within tolerance.
- After trimming, content is placed with equal padding on all four sides.
- A window capture's shadow region counts as margin.
- The rest is unchanged: Balance stays on by default, and a manual crop still turns it off.

### Capture quality
- The area-capture composition keeps the shared output scale at the highest selected display scale.
- Each display's part is drawn with high interpolation quality.
- Destination rectangles are computed in integer pixels from a single rounding of the union, so neighbouring parts meet without a seam.
- The single-display path stays an exact 1:1 copy.

### Clipboard
- The copied image's point size is set to its pixel size divided by the capture's scale. All pixels are kept.

### Save format
- The default for JPEG-by-default becomes false.
- The stored preference is migrated once to PNG for existing installs; a one-time migration flag records that this happened.
- The JPEG option and its quality setting stay available.

### Memory
- Closing an Editor releases its source, preview proxy, quick-copy output and background proxy.
- The last closed screenshot is written to a single file in the app's support folder, together with its edit state, and released from memory. Reopen reads it back.
- The app keeps its existing accessory (menu-bar) mode after the last window closes.
- A measurement script records resident memory and CPU of the running app in four states:
  - fresh launch to Home;
  - after opening and closing three Editors;
  - after closing Home;
  - after 60 s idle.
  The results are recorded in the performance notes before and after the work.

### Icon
- The app icon moves to a layered icon that carries light, dark, tinted and clear appearances, drawn from the current artwork.
- The owner approves the variants before release.
- The bundle verification script checks that the variants are present.

## Testing Decisions

- A good test exercises external behaviour: pixels, dimensions, alpha, stored values, visible controls, undo. It never checks private structure. That follows the repo's contributing guidance, which asks for meaningful pixels, dimensions, alpha, undo and failure paths.
- **Two existing seams only, and no new test layer:**
  1. **Core tests**, run under XCTest or the native assertion fallback:
     - arrow and text rendering: shape coverage, white outline present, shadow present, colour changes fill only, the three Size steps produce distinct sizes, the dashed box never appears in rendered output (prior art: renderer and canvas markup tests);
     - Windows and Mac arrow and text output staying equal (prior art: parity tests);
     - Balance: full trim of uneven margins, equal padding, no trimming into non-uniform content, window shadow treated as margin (prior art: balance differential and edge coverage tests);
     - the multi-display capture plan: integer destination rects, no seam, max-scale output (prior art: capture geometry tests);
     - the shortcut map: defaults, conflict detection, swap, fixed keys refused, reset, persistence round trip, defaults-only-diff storage (prior art: persistence tests);
     - the closed-screenshot store: write, read back, replace (prior art: persistence tests).
  2. **In-app platform checks**, run by the repo's check script:
     - Home: opens at launch, shows actions, shows the grid when history exists, shows the hint when history is off, Settings button present;
     - the Shortcuts section: rows present, clash shows a swap offer, restore defaults works;
     - Editor key dispatch: 1 and 2 select tools, repeat press steps the size, a step on a selection is undoable;
     - clipboard point size equals pixel size divided by scale;
     - PNG is the default after migration;
     - closing an Editor releases its images.
     Prior art: the editor chrome, capture, image work and inset automatic checks.
- **Visual review:** the studio snapshot tool regenerates editor and Home snapshots for a manual look, alongside the measurement script for memory.
- **Manual on a real Mac:** capture across two monitors of different scale, and paste into at least two apps. The contributing guide already lists GUI capture and cross-app delivery as manual checks.

## Out of Scope

- Windows work beyond the arrow and text renderer: Home, shortcuts, capture quality, memory and icon on Windows.
- Wide-colour (Display P3) preservation. Captures stay converted to sRGB, a known limit.
- A curved arrow. It is a possible later addition; this spec ships a straight arrow.
- A user-facing picker for alternate app icons.
- Remapping fixed macOS keys or menu-bar items.
- Any idle memory target that requires quitting the app. The app stays resident so Global shortcuts work.

## Further Notes

- Idle memory was measured at 72.6 MiB in the existing performance notes. A realistic floor for a resident AppKit menu-bar app is roughly 30 to 45 MiB. The goal is as low as possible after the last window closes, reported from real measurement, not a promised number.
- The arrow and text look is our own drawing of the filled, outlined, shadowed style from the owner's reference. No third-party artwork is copied.
- Ship as one release through the existing package and appcast scripts after owner QA.
