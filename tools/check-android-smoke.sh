#!/bin/bash
# Install the examples APK on a booted emulator or device, then check that the
# app renders, survives a pause and resume, and consumes the Android back
# button. The APK must already be in bin/android.
#
# The examples call engine.back_button_set_mode(.Escape), so Back must pause the
# app instead of ending it. The script force-stops the app at the end.
#
# Usage:
#   tools/check-android-smoke.sh [apk]
#
# Environment:
#   ANDROID_PACKAGE  package name (default: com.karl2d.examples)
#   ADB              adb command (default: adb)
#   ANDROID_TIMEOUT  seconds to wait for a rendered frame (default: 60)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
apk="${1:-$root/bin/android/examples.apk}"
package="${ANDROID_PACKAGE:-com.karl2d.examples}"
adb="${ADB:-adb}"
wait_seconds="${ANDROID_TIMEOUT:-60}"

if [ ! -f "$apk" ]; then
  echo "android-smoke: $apk is missing; run make android" >&2
  exit 1
fi
if ! command -v "$adb" >/dev/null 2>&1; then
  echo "android-smoke: adb is required" >&2
  exit 1
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "android-smoke: ffmpeg is required to inspect the screenshot" >&2
  exit 1
fi

tmp="$(mktemp -d)"
cleanup() {
  rm -rf "$tmp"
}
trap cleanup EXIT

adb_shell() {
  "$adb" shell "$@" | tr -d '\r'
}

echo "android-smoke: waiting for the device"
"$adb" wait-for-device
for _ in $(seq 1 120); do
  if [ "$(adb_shell getprop sys.boot_completed)" = "1" ]; then
    break
  fi
  sleep 1
done
if [ "$(adb_shell getprop sys.boot_completed)" != "1" ]; then
  echo "android-smoke: the device did not finish booting" >&2
  exit 1
fi

adb_shell settings put global hide_error_dialogs 1 >/dev/null 2>&1 || true
adb_shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
adb_shell wm dismiss-keyguard >/dev/null 2>&1 || true

echo "android-smoke: installing $apk"
"$adb" uninstall "$package" >/dev/null 2>&1 || true
if ! "$adb" install "$apk" >"$tmp/install.log" 2>&1; then
  cat "$tmp/install.log" >&2
  echo "android-smoke: the APK did not install" >&2
  exit 1
fi
"$adb" logcat -c >/dev/null 2>&1 || true

component="$(adb_shell cmd package resolve-activity --brief "$package" | grep '/' | tail -n 1)"
if [ -z "$component" ]; then
  echo "android-smoke: cannot resolve the activity for $package" >&2
  exit 1
fi

echo "android-smoke: starting $component"
if ! "$adb" shell am start -W -n "$component" >"$tmp/start.log" 2>&1; then
  cat "$tmp/start.log" >&2
  echo "android-smoke: the app did not start" >&2
  exit 1
fi

frame_ok() {
  ffmpeg -hide_banner -i "$1" -vf signalstats,metadata=print \
    -f null - >"$tmp/stats.log" 2>&1 || return 1
  ymin="$(sed -n 's/.*lavfi\.signalstats\.YMIN=\([0-9.]*\).*/\1/p' "$tmp/stats.log" | head -n 1)"
  ymax="$(sed -n 's/.*lavfi\.signalstats\.YMAX=\([0-9.]*\).*/\1/p' "$tmp/stats.log" | head -n 1)"
  if [ -z "$ymin" ] || [ -z "$ymax" ]; then
    return 1
  fi
  awk -v lo="$ymin" -v hi="$ymax" 'BEGIN { exit !(hi > 60 && lo < 200 && hi - lo > 30) }'
}

app_running() {
  adb_shell ps -A 2>/dev/null | grep -q "${package:0:15}"
}

dump_logcat() {
  "$adb" logcat -d -v brief 2>/dev/null | tail -n 80 >&2 || true
}

check_no_crash() {
  "$adb" logcat -d -v brief >"$tmp/logcat.txt" 2>/dev/null || true
  if grep -Eq "Fatal signal.*$package|Process: $package|ANR in $package|Force finishing.*$package" "$tmp/logcat.txt"; then
    grep -E "Fatal signal.*$package|Process: $package|ANR in $package|Force finishing.*$package" "$tmp/logcat.txt" >&2
    echo "android-smoke: the app crashed" >&2
    return 1
  fi
}

seen=false
rendered=false
for _ in $(seq 1 "$wait_seconds"); do
  if app_running; then
    seen=true
    "$adb" exec-out screencap -p >"$tmp/shot.png" 2>/dev/null || true
    if [ -s "$tmp/shot.png" ] && frame_ok "$tmp/shot.png"; then
      rendered=true
      break
    fi
  fi
  sleep 1
done

if [ "$seen" != true ]; then
  dump_logcat
  echo "android-smoke: the app is not running" >&2
  exit 1
fi
if [ "$rendered" != true ]; then
  dump_logcat
  echo "android-smoke: the app did not render a frame" >&2
  exit 1
fi
if ! check_no_crash; then
  dump_logcat
  exit 1
fi

echo "android-smoke: the app rendered"

echo "android-smoke: pressing back"
"$adb" shell input keyevent KEYCODE_BACK >/dev/null
sleep 2
if ! app_running; then
  dump_logcat
  echo "android-smoke: back ended the app; the examples should use Escape mode" >&2
  exit 1
fi
if ! check_no_crash; then
  dump_logcat
  exit 1
fi

echo "android-smoke: pausing and resuming"
"$adb" shell input keyevent KEYCODE_HOME >/dev/null
sleep 2
"$adb" shell am start -W -n "$component" >/dev/null
resumed=false
for _ in $(seq 1 "$wait_seconds"); do
  if app_running; then
    resumed=true
    break
  fi
  sleep 1
done
if [ "$resumed" != true ]; then
  dump_logcat
  echo "android-smoke: the app did not resume" >&2
  exit 1
fi
if ! check_no_crash; then
  dump_logcat
  exit 1
fi

"$adb" shell am force-stop "$package" >/dev/null
echo "android-smoke: render, back button, and pause/resume ok"
