# 07: Perfectly balanced screenshots

**What to build:** **Balance** trims every flat-colour margin from each edge (not just conservatively), stopping at the first non-uniform row or column, then places the content with equal padding on all four sides. A window capture's shadow counts as margin. Balance stays on by default and a manual crop still turns it off.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [x] Uneven flat margins are fully trimmed; real content never trimmed
- [x] Content centred with equal padding on all sides
- [x] Window shadow treated as margin
- [x] Default on; manual crop disables; toggle restores
- [x] Core tests (extend balance differential and edge coverage tests)
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
