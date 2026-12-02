# 02: Bold outlined arrow and text

**What to build:** Arrows draw as one filled, tapered shape with a solid triangular head and rounded tail, a white outline and a soft drop shadow. Text draws in a heavy weight with the same white outline and shadow. The default annotation colour is red; the colour well changes only the fill. While text is edited or selected the Editor shows a dashed box around it, which never appears in copies or saves. Older documents redraw in the new style. The Windows renderer draws arrow and text the same way so parity tests stay green.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Shared renderer draws the new arrow and text; preview and export identical
- [ ] Default annotation colour is red; outline always white
- [ ] Dashed text box is Editor chrome only
- [ ] Windows renderer updated to match; parity tests pass
- [ ] Core tests: filled shape coverage, white outline pixels, shadow pixels, colour changes fill only, no dashed box in rendered output
- [ ] scripts/check.sh passes
