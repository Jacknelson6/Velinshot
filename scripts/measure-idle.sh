#!/bin/bash
# Measures resident memory and CPU of a Velinshot build in four states:
#   1 fresh launch to Home, 2 after opening and closing three Editors, 3 after closing Home, 4 after 60 s more idle.
# The owner's settings, history and Application Support are never read or written:
# - CFFIXED_USER_HOME and HOME point at a fresh temporary folder, which moves Application Support (history,
#   the closed screenshot, presets) there.
# - cfprefsd ignores CFFIXED_USER_HOME, so the app runs as a copy with a throwaway bundle identifier; its
#   UserDefaults (app settings and Sparkle's) land in a throwaway domain that is deleted afterwards.
# The hidden --measure-script
# launch argument (Sources/Velinshot/MeasureScript.swift) opens and closes the windows in-process; this script
# only waits fixed times and samples. A build without that argument stays in state 1 throughout.
#
# Usage: scripts/measure-idle.sh path/to/Velinshot.app [runs] [results.tsv]
# Output: one tab-separated line per state and run: build, run, state, RSS MiB, footprint MiB, CPU % over the window.
set -euo pipefail
APP="${1:?usage: measure-idle.sh path/to/Velinshot.app [runs] [results.tsv]}"
RUNS="${2:-2}"
OUT="${3:-/dev/stdout}"
EXE="$APP/Contents/MacOS/Velinshot"
[ -x "$EXE" ] || { echo "No Velinshot executable in $APP" >&2; exit 1; }
WINDOW=10 # seconds per CPU sample

REAL_SUPPORT="$HOME/Library/Application Support/Velinshot"
REAL_PREFS="$HOME/Library/Preferences/com.jacknelson.velinshot.plist"
fingerprint() { { ls -laR "$REAL_SUPPORT" 2>/dev/null; stat -f '%m %z' "$REAL_PREFS" 2>/dev/null; } | shasum | cut -c1-16; }

cpu_seconds() { # cumulative CPU time of a pid in seconds, from ps "[[dd-]hh:]mm:ss.cc"
  ps -o time= -p "$1" | awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; printf "%.2f", s }'
}
footprint_mib() { # physical footprint, the figure Activity Monitor shows as Memory
  footprint -p "$1" -f bytes 2>/dev/null | awk '/Footprint:/ { for (i = 1; i < NF; i++) if ($i == "Footprint:") { printf "%.1f", $(i + 1) / 1048576; exit } }'
}

sample() { # pid build run state
  local before after rss fp
  before=$(cpu_seconds "$1"); sleep "$WINDOW"; after=$(cpu_seconds "$1")
  rss=$(ps -o rss= -p "$1" | awk '{ printf "%.1f", $1 / 1024 }'); fp=$(footprint_mib "$1")
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$2" "$3" "$4" "$rss" "${fp:-n/a}" "$(awk -v a="$before" -v b="$after" -v w="$WINDOW" 'BEGIN { printf "%.2f", (b - a) / w * 100 }')" >> "$OUT"
}
wait_until() { local remaining=$(( $1 - SECONDS )); [ "$remaining" -gt 0 ] && sleep "$remaining"; return 0; }

BUILD="$(basename "$APP")"
[ "$OUT" = /dev/stdout ] || printf 'build\trun\tstate\trss_mib\tfootprint_mib\tcpu_percent\n' > "$OUT"
for run in $(seq 1 "$RUNS"); do
  ISOLATED="$(mktemp -d "${TMPDIR:-/tmp}/velinshot-measure.XXXXXX")"
  DOMAIN="com.jacknelson.velinshot.measure.$(basename "$ISOLATED" | tr -cd 'A-Za-z0-9')"
  ditto "$APP" "$ISOLATED/Velinshot.app"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $DOMAIN" "$ISOLATED/Velinshot.app/Contents/Info.plist"
  codesign --force --deep --sign - "$ISOLATED/Velinshot.app" >/dev/null 2>&1
  BEFORE=$(fingerprint)
  SECONDS=0
  CFFIXED_USER_HOME="$ISOLATED" HOME="$ISOLATED" "$ISOLATED/Velinshot.app/Contents/MacOS/Velinshot" --measure-script > "$ISOLATED/app.log" 2>&1 &
  PID=$!
  trap 'kill "$PID" 2>/dev/null || true' EXIT
  wait_until 8;   sample "$PID" "$BUILD" "$run" "1 Home after launch"
  wait_until 40;  sample "$PID" "$BUILD" "$run" "2 three Editors closed"
  wait_until 62;  sample "$PID" "$BUILD" "$run" "3 Home closed"
  wait_until 132; sample "$PID" "$BUILD" "$run" "4 after 60 s idle"
  kill "$PID" 2>/dev/null || true; wait "$PID" 2>/dev/null || true; trap - EXIT
  defaults delete "$DOMAIN" >/dev/null 2>&1 || true; rm -f "$HOME/Library/Preferences/$DOMAIN.plist"
  # Isolation proof: the app wrote inside the temporary home and nothing changed in the real one.
  [ "$(fingerprint)" = "$BEFORE" ] || { echo "Real Velinshot settings or support files changed during run $run" >&2; exit 1; }
  echo "run $run: isolated home $ISOLATED, $(grep -c measure-script "$ISOLATED/app.log" || true) markers, $(find "$ISOLATED/Library" -type f 2>/dev/null | wc -l | tr -d ' ') files written there" >&2
  rm -rf "$ISOLATED"
done
