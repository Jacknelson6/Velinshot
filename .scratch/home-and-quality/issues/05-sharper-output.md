# 05: PNG by default and true-size clipboard

**What to build:** Saved screenshots default to PNG, including existing installs through a one-time migration; JPEG and its quality setting stay available. A copied screenshot keeps every pixel but tells other apps its true on-screen size, so it pastes at the right size instead of double.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [x] Default save format PNG; one-time migration flips existing installs and records that it ran
- [x] JPEG option and quality remain in Settings
- [x] Copied image point size equals pixel size divided by capture scale; pixel data unchanged
- [x] In-app checks: PNG default after migration; clipboard size
- [x] scripts/check.sh passes (fallback-check.sh all, SwiftPM broken locally)
