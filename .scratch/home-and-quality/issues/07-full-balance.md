# 07: Perfectly balanced screenshots

**What to build:** **Balance** trims every flat-colour margin from each edge (not just conservatively), stopping at the first non-uniform row or column, then places the content with equal padding on all four sides. A window capture's shadow counts as margin. Balance stays on by default and a manual crop still turns it off.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Uneven flat margins are fully trimmed; real content never trimmed
- [ ] Content centred with equal padding on all sides
- [ ] Window shadow treated as margin
- [ ] Default on; manual crop disables; toggle restores
- [ ] Core tests (extend balance differential and edge coverage tests)
- [ ] scripts/check.sh passes
