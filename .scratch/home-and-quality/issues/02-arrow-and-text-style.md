# 02: Bold outlined arrow and text

**What to build:** Arrows draw as one filled, tapered shape with a solid triangular head and rounded tail, a white outline and a soft drop shadow. Text draws in a heavy weight with the same white outline and shadow. The default annotation colour is red; the colour well changes only the fill. While text is edited or selected the Editor shows a dashed box around it, which never appears in copies or saves. Older documents redraw in the new style. The Windows renderer draws arrow and text the same way so parity tests stay green.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [x] Shared renderer draws the new arrow and text; preview and export identical
- [x] Default annotation colour is red; outline always white
- [x] Dashed text box is Editor chrome only (editing box not checked by eye; no GUI run)
- [ ] Windows renderer updated to match; parity tests pass (C# mirrored and macOS ParityTests golden pass, but the C# build and Velinshot.Checks were not run: no .NET here)
- [x] Core tests: filled shape coverage, white outline pixels, shadow pixels, colour changes fill only, no dashed box in rendered output
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
