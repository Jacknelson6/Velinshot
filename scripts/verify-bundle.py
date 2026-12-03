#!/usr/bin/env python3
"""Validate app contents and report the signature that is actually present."""
import argparse
import json
from pathlib import Path
import plistlib
import subprocess
from sparkle_support import linkage, update_configuration, verify_framework, verify_production_binary

parser = argparse.ArgumentParser()
parser.add_argument('bundle', type=Path)
parser.add_argument('--require-developer-id', action='store_true')
parser.add_argument('--require-notarized', action='store_true')
parser.add_argument('--require-updater', action='store_true')
args = parser.parse_args()
bundle = args.bundle.resolve()

def require(condition, message):
    if not condition:
        raise SystemExit(message)

require(bundle.is_dir(), f'App bundle is missing: {bundle}')
info = plistlib.loads((bundle / 'Contents/Info.plist').read_bytes())
require(info.get('CFBundleIdentifier') == 'com.jacknelson.velinshot', 'Unexpected bundle identifier.')
require(info.get('LSMinimumSystemVersion') == '14.0', 'Unexpected minimum macOS version.')
require(info.get('CFBundleExecutable') == 'Velinshot', 'Unexpected app executable.')
binary = bundle / 'Contents/MacOS/Velinshot'
require(binary.is_file() and binary.stat().st_size > 100_000, 'App executable is missing or incomplete.')
icon = bundle / 'Contents/Resources/AppIcon.icns'
require(icon.is_file() and icon.stat().st_size > 1000, 'App icon is missing or incomplete.')
require(info.get('CFBundleIconFile') == 'AppIcon', 'CFBundleIconFile must name AppIcon.icns for older macOS.')
assets = bundle / 'Contents/Resources/Assets.car'
icon_variants = 'AppIcon.icns only'
if assets.exists() or 'CFBundleIconName' in info:
    require(info.get('CFBundleIconName') == 'AppIcon', 'CFBundleIconName must name the AppIcon in Assets.car.')
    require(assets.is_file() and assets.stat().st_size > 1000, 'Assets.car is missing or incomplete.')
    renditions = json.loads(subprocess.run(['assetutil', '--info', str(assets)], check=True, capture_output=True, text=True).stdout)
    appearances = {entry.get('Appearance') for entry in renditions[1:]
                   if entry.get('Name') == 'AppIcon' and entry.get('AssetType') == 'IconImageStack'}
    missing = {'NSAppearanceNameAqua', 'NSAppearanceNameDarkAqua', 'ISAppearanceTintable'} - appearances
    require(not missing, f'Assets.car AppIcon lacks appearance stacks: {sorted(missing)}')
    icon_variants = 'Assets.car light, dark and tintable AppIcon plus AppIcon.icns'
for preset in ('Dark', 'Light', 'Tinted'):
    image = bundle / f'Contents/Resources/AppIcon-{preset}.png'
    require(image.is_file() and image.stat().st_size > 1000, f'App icon preset is missing: {image.name}')
require(info.get('NSDockTilePlugIn') == 'VelinshotDock.docktileplugin', 'NSDockTilePlugIn must name the Dock tile plug-in.')
dock_plugin = bundle / 'Contents/PlugIns/VelinshotDock.docktileplugin'
dock_info = plistlib.loads((dock_plugin / 'Contents/Info.plist').read_bytes())
require(dock_info.get('NSPrincipalClass') == 'VelinshotDockTilePlugIn', 'The Dock tile plug-in names the wrong principal class.')
linkage(dock_plugin / 'Contents/MacOS' / dock_info['CFBundleExecutable'], bundle)
subprocess.run(['codesign', '--verify', '--strict', str(dock_plugin)], check=True, capture_output=True)
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(bundle)], check=True, capture_output=True)
signature = subprocess.run(['codesign', '--display', '--verbose=4', str(bundle)],
                           check=True, capture_output=True, text=True).stderr
developer_id = 'Authority=Developer ID Application:' in signature
signature_kind = 'Developer ID' if developer_id else ('ad-hoc' if 'Signature=adhoc' in signature else 'other')
if args.require_developer_id or args.require_notarized:
    require(developer_id, 'This operation requires a Developer ID Application signature.')
    require('(runtime)' in signature and 'Timestamp=' in signature,
            'Developer ID distribution requires hardened runtime and a secure timestamp.')
if args.require_notarized:
    subprocess.run(['xcrun', 'stapler', 'validate', str(bundle)], check=True, capture_output=True)
    subprocess.run(['spctl', '--assess', '--type', 'execute', str(bundle)], check=True, capture_output=True)
verify_framework(bundle, require_developer_id=args.require_developer_id or args.require_notarized)
if args.require_updater:
    update_configuration(info)
    verify_production_binary(binary)
total = sum(path.stat().st_size for path in bundle.rglob('*') if path.is_file())
trust = '; notarization and Gatekeeper verified' if args.require_notarized else '; notarization not checked'
print(f'Bundle verified: {total:,} bytes; {icon_variants}; stable identity, {signature_kind} signature, system frameworks plus pinned Sparkle 2.10.1{trust}.')
