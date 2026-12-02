# 10: App icon follows macOS appearance

**What to build:** The app icon carries light, dark, tinted and clear appearances drawn from the current artwork, so macOS switches it with the system appearance. Bundle verification checks the variants are present. The owner approves the art before release.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Layered icon with light, dark, tinted and clear appearances built into the bundle
- [ ] Older macOS still shows the existing icon
- [ ] verify-bundle checks the variants
- [ ] Preview images of each variant produced for owner approval
- [ ] scripts/check.sh passes
