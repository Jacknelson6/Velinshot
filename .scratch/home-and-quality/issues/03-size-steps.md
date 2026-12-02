# 03: Press the tool key again to step size

**What to build:** With the arrow tool active, pressing its key again (1, A, or any remapped key) steps the **Size step** Small → Medium → Large → Small. Same for text. If an arrow or text is selected it resizes through the normal undoable edit; otherwise the step sets the size for the next one drawn. A small transient label shows the new size.

**Blocked by:** 01, 02.

**Status:** ready-for-agent

- [ ] Three Size steps per tool map to fixed widths (arrow) and font sizes (text)
- [ ] Repeat press advances and wraps
- [ ] Selected annotation resizes; undo restores it
- [ ] Unselected press sets the size for the next annotation
- [ ] Transient size label appears
- [ ] In-app checks cover repeat press, wrap, selection resize and undo
- [ ] scripts/check.sh passes
