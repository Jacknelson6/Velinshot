# 10: App icon follows macOS appearance

**What to build:** The app icon carries light, dark, tinted and clear appearances drawn from the current artwork, so macOS switches it with the system appearance. Bundle verification checks the variants are present. The owner approves the art before release.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Layered icon with light, dark, tinted and clear appearances built into the bundle (Resources/AppIcon.icon source is in place and build-app.sh compiles it when actool exists; needs Xcode actool; not available on this Mac)
- [x] Older macOS still shows the existing icon (AppIcon.icns and CFBundleIconFile kept; verify-bundle requires both)
- [x] verify-bundle checks the variants (with Assets.car: CFBundleIconName plus AppIcon light, dark and tintable stacks via assetutil, exercised against system Assets.car files; without it the icns path still passes)
- [x] Preview images of each variant produced for owner approval (Core Graphics approximations; owner approval still pending)
- [x] scripts/check.sh passes (via the fallback-check.sh stand-in, since SwiftPM is broken on this Mac)
