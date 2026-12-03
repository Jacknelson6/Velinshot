#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
signing_identity="${VELINSHOT_SIGNING_IDENTITY-}"
if [ "${VELINSHOT_SIGNING_IDENTITY+x}" = x ]; then
  case "$signing_identity" in
    "Developer ID Application:"*) ;;
    *) printf 'VELINSHOT_SIGNING_IDENTITY must name a Developer ID Application certificate.\n' >&2; exit 2 ;;
  esac
  if ! security find-identity -v -p codesigning | grep -F -- "\"$signing_identity\"" >/dev/null; then
    printf 'The requested Developer ID Application identity is not available in this keychain.\n' >&2
    exit 2
  fi
fi
swift build -c release -j 2
binary_dir="$(swift build -c release --show-bin-path)"
bundle_path="${1:-build/Velinshot.app}"
mkdir -p "$bundle_path/Contents/MacOS" "$bundle_path/Contents/Resources"
cp "$binary_dir/Velinshot" "$bundle_path/Contents/MacOS/Velinshot"
if [ -f Resources/AppIcon.png ]; then
  iconset_dir="build/Velinshot.iconset"
  mkdir -p "$iconset_dir"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Resources/AppIcon.png --out "$iconset_dir/icon_${size}x${size}.png" >/dev/null
    retina_size=$((size * 2))
    sips -z "$retina_size" "$retina_size" Resources/AppIcon.png --out "$iconset_dir/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$iconset_dir" --output "$bundle_path/Contents/Resources/AppIcon.icns"
fi
cp Resources/Info.plist "$bundle_path/Contents/Info.plist"
# App icon presets for Settings, the running Dock icon and the Dock tile plug-in.
cp Resources/Icons/AppIcon-*.png "$bundle_path/Contents/Resources/"
# The Dock tile plug-in draws the chosen App icon on a pinned Dock icon while Velinshot is closed.
dock_plugin="$bundle_path/Contents/PlugIns/VelinshotDock.docktileplugin"
rm -rf "$dock_plugin"; mkdir -p "$dock_plugin/Contents/MacOS"
cp DockTile/Info.plist "$dock_plugin/Contents/Info.plist"
swiftc -O -parse-as-library -module-name VelinshotDock -Xlinker -bundle -target "$(uname -m)-apple-macos14.0" \
  DockTile/VelinshotDockTilePlugIn.swift -o "$dock_plugin/Contents/MacOS/VelinshotDock"
# macOS 26 draws Resources/AppIcon.icon light, dark, tinted or clear from Assets.car (CFBundleIconName);
# older macOS keeps AppIcon.icns (CFBundleIconFile). Compiling the .icon needs Xcode's actool.
rm -f "$bundle_path/Contents/Resources/Assets.car"
if [ -d Resources/AppIcon.icon ] && xcrun --find actool >/dev/null 2>&1; then
  actool_dir="$PWD/build/actool"; rm -rf "$actool_dir"; mkdir -p "$actool_dir"
  minimum_macos="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Resources/Info.plist)"
  xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$actool_dir" --app-icon AppIcon --platform macosx \
    --target-device mac --minimum-deployment-target "$minimum_macos" --output-partial-info-plist "$actool_dir/partial.plist" \
    --errors --warnings >"$PWD/build/actool.log" || true
  if [ -f "$actool_dir/Assets.car" ]; then
    cp "$actool_dir/Assets.car" "$bundle_path/Contents/Resources/Assets.car"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$bundle_path/Contents/Info.plist"
  else
    # Icon Composer .icon files need Xcode 26 or later; older actool compiles nothing.
    printf 'Icon appearance variants skipped: this actool cannot compile AppIcon.icon (needs Xcode 26), bundling AppIcon.icns only.\n'
  fi
else
  printf 'Icon appearance variants skipped: Xcode actool is not available, bundling AppIcon.icns only.\n'
fi
python3 scripts/sparkle_support.py embed "$bundle_path" --identity "$signing_identity"
python3 - "$bundle_path/Contents/Resources/BuildInfo.json" <<'PY'
import json, plistlib, subprocess, sys
from pathlib import Path

def git(*arguments):
    result = subprocess.run(['git', *arguments], capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else None

info = plistlib.loads(Path('Resources/Info.plist').read_bytes())
revision = git('rev-parse', 'HEAD')
status = git('status', '--porcelain', '--untracked-files=normal')
metadata = {'sourceRevision': revision, 'sourceDirty': None if status is None else bool(status),
            'version': info['CFBundleShortVersionString'], 'build': info['CFBundleVersion']}
Path(sys.argv[1]).write_text(json.dumps(metadata, indent=2, sort_keys=True) + '\n')
PY
if [ "${VELINSHOT_SIGNING_IDENTITY+x}" = x ]; then
  codesign --force --sign "$signing_identity" --options runtime --timestamp "$dock_plugin"
  codesign --force --sign "$signing_identity" --options runtime --timestamp "$bundle_path"
else
  codesign --force --sign - "$dock_plugin"
  codesign --force --sign - "$bundle_path"
fi
codesign --verify --deep --strict "$bundle_path"
plutil -lint "$bundle_path/Contents/Info.plist"
du -sh "$bundle_path"
printf 'Built %s\n' "$bundle_path"
