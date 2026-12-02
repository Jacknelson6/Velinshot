# 06: Seamless captures across displays of different scale

**What to build:** An area selection spanning a Retina and a non-Retina display is saved at the Retina scale, the non-Retina part enlarged with high-quality interpolation, and the parts meet with no seam or 1px offset. A single-display capture stays an exact native-pixel copy.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [x] Capture plan computes integer destination rects from one rounding of the union
- [x] Composition uses high interpolation; single-display path unchanged
- [x] Core capture geometry tests cover mixed scales, adjacent parts share an edge, no gaps or overlaps
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
- [ ] Manual check on a real two-monitor setup noted as pending in the PR (pending: needs a physical Retina plus non-Retina pair)
