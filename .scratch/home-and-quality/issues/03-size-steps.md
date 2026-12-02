# 03: Press the tool key again to step size

**What to build:** With the arrow tool active, pressing its key again (1, A, or any remapped key) steps the **Size step** Small → Medium → Large → Small. Same for text. If an arrow or text is selected it resizes through the normal undoable edit; otherwise the step sets the size for the next one drawn. A small transient label shows the new size.

**Blocked by:** 01, 02.

**Status:** done

- [x] Three Size steps per tool map to fixed widths (arrow) and font sizes (text)
- [x] Repeat press advances and wraps
- [x] Selected annotation resizes; undo restores it
- [x] Unselected press sets the size for the next annotation
- [x] Transient size label appears
- [x] In-app checks cover repeat press, wrap, selection resize and undo
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
