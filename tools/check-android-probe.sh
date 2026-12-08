#!/bin/bash
# Install the Android probe APK and check its runtime markers. The probe covers
# APK assets, app-storage saves, audio clip loading, touch, both Back button
# modes, rendering, clean shutdown, and debug-build leaks.
#
# Usage:
#   tools/check-android-probe.sh [apk]
#
# Environment:
#   ANDROID_PACKAGE  package name (default: com.karl2d.android_probe)
#   ADB              adb command (default: adb)
#   ANDROID_TIMEOUT  seconds to wait for a frame (default: 60)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
apk="${1:-$root/bin/android/android_probe.apk}"
package="${ANDROID_PACKAGE:-com.karl2d.android_probe}"
adb="${ADB:-adb}"
wait_seconds="${ANDROID_TIMEOUT:-60}"

if [ ! -f "$apk" ]; then
  echo "android-probe: $apk is missing; run make android GAME=android_probe" >&2
  exit 1
fi
if ! command -v "$adb" >/dev/null 2>&1; then
  echo "android-probe: adb is required" >&2
  exit 1
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "android-probe: ffmpeg is required to inspect the screenshot" >&2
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

app_running() {
  adb_shell ps -A 2>/dev/null | grep -q "${package:0:15}"
}

dump_logcat() {
  "$adb" logcat -d -v brief 2>/dev/null | tail -n 100 >&2 || true
}

dump_app_log() {
  "$adb" logcat -d -v brief 2>/dev/null | grep -F "android_probe" | tail -n 60 >&2 || true
}

dump_frame_stats() {
  shot="$1"
  mkdir -p bin/android
  cp "$shot" bin/android/android_probe-failure.png 2>/dev/null || true
  for entry in "red:iw/4:ih/4:iw/8:ih/8" \
    "green:iw/4:ih/4:5*iw/8:ih/8" \
    "blue:iw/4:ih/4:iw/8:5*ih/8" \
    "white:iw/4:ih/4:5*iw/8:5*ih/8"; do
    label="${entry%%:*}"
    crop="${entry#*:}"
    if read_stats "$shot" "$crop"; then
      echo "android-probe: $label Y=$stat_y U=$stat_u V=$stat_v" >&2
    fi
  done
}

check_no_crash() {
  "$adb" logcat -d -v brief >"$tmp/logcat.txt" 2>/dev/null || true
  if grep -Eq "Fatal signal.*$package|Process: $package|ANR in $package|Force finishing.*$package" "$tmp/logcat.txt"; then
    grep -E "Fatal signal.*$package|Process: $package|ANR in $package|Force finishing.*$package" "$tmp/logcat.txt" >&2
    echo "android-probe: the app crashed" >&2
    return 1
  fi
}

wait_for_log() {
  marker="$1"
  seconds="$2"
  for _ in $(seq 1 "$seconds"); do
    if "$adb" logcat -d -v brief 2>/dev/null | grep -Fq "$marker"; then
      return 0
    fi
    sleep 1
  done
  return 1
}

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

read_stats() {
  shot="$1"
  crop="$2"
  stats="$(ffmpeg -hide_banner -i "$shot" \
    -vf "crop=$crop,signalstats,metadata=print" \
    -frames:v 1 -f null - 2>&1)" || return 1
  stat_y="$(sed -n 's/.*lavfi\.signalstats\.YAVG=\([0-9.]*\).*/\1/p' <<<"$stats" | head -n 1)"
  stat_u="$(sed -n 's/.*lavfi\.signalstats\.UAVG=\([0-9.]*\).*/\1/p' <<<"$stats" | head -n 1)"
  stat_v="$(sed -n 's/.*lavfi\.signalstats\.VAVG=\([0-9.]*\).*/\1/p' <<<"$stats" | head -n 1)"
  [ -n "$stat_y" ] && [ -n "$stat_u" ] && [ -n "$stat_v" ]
}

probe_frame_ok() {
  shot="$1"
  frame_ok "$shot" || return 1

  read_stats "$shot" "iw/4:ih/4:iw/8:ih/8" || return 1
  awk -v y="$stat_y" -v u="$stat_u" -v v="$stat_v" \
    'BEGIN { exit !(v > 150 && u < 130) }' || return 1

  read_stats "$shot" "iw/4:ih/4:5*iw/8:ih/8" || return 1
  awk -v y="$stat_y" -v u="$stat_u" -v v="$stat_v" \
    'BEGIN { exit !(y > 90 && u < 110 && v < 110) }' || return 1

  read_stats "$shot" "iw/4:ih/4:iw/8:5*ih/8" || return 1
  awk -v y="$stat_y" -v u="$stat_u" -v v="$stat_v" \
    'BEGIN { exit !(u > 150 && v < 170) }' || return 1

  read_stats "$shot" "iw/4:ih/4:5*iw/8:5*ih/8" || return 1
  awk -v y="$stat_y" -v u="$stat_u" -v v="$stat_v" \
    'BEGIN { exit !(y > 170 && u > 90 && u < 170 && v > 90 && v < 170) }' || return 1
}

echo "android-probe: waiting for the device"
"$adb" wait-for-device
for _ in $(seq 1 120); do
  if [ "$(adb_shell getprop sys.boot_completed)" = "1" ]; then
    break
  fi
  sleep 1
done
if [ "$(adb_shell getprop sys.boot_completed)" != "1" ]; then
  echo "android-probe: the device did not finish booting" >&2
  exit 1
fi

adb_shell settings put global hide_error_dialogs 1 >/dev/null 2>&1 || true
adb_shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
adb_shell wm dismiss-keyguard >/dev/null 2>&1 || true

echo "android-probe: installing $apk"
"$adb" uninstall "$package" >/dev/null 2>&1 || true
if ! "$adb" install "$apk" >"$tmp/install.log" 2>&1; then
  cat "$tmp/install.log" >&2
  echo "android-probe: the APK did not install" >&2
  exit 1
fi
"$adb" logcat -c >/dev/null 2>&1 || true

component="$(adb_shell cmd package resolve-activity --brief "$package" | grep '/' | tail -n 1)"
if [ -z "$component" ]; then
  echo "android-probe: cannot resolve the activity for $package" >&2
  exit 1
fi

echo "android-probe: starting $component"
if ! "$adb" shell am start -W -n "$component" >"$tmp/start.log" 2>&1; then
  cat "$tmp/start.log" >&2
  echo "android-probe: the app did not start" >&2
  exit 1
fi

if ! wait_for_log "probe ready" "$wait_seconds"; then
  dump_logcat
  echo "android-probe: the probe did not reach ready" >&2
  exit 1
fi
if ! wait_for_log "probe frame ok" "$wait_seconds"; then
  dump_app_log
  dump_logcat
  echo "android-probe: the probe did not present a frame" >&2
  exit 1
fi
sleep 5

for marker in "probe image ok" "probe audio ok"; do
  if ! wait_for_log "$marker" 5; then
    dump_logcat
    echo "android-probe: missing marker: $marker" >&2
    exit 1
  fi
done

if ! "$adb" logcat -d -v brief 2>/dev/null |
  grep -Eq 'probe save ok:.*cwd=/data/.*android_probe/files'; then
  dump_logcat
  echo "android-probe: saves are not under the app files directory" >&2
  exit 1
fi

seen=false
rendered=false
for _ in $(seq 1 "$wait_seconds"); do
  if app_running; then
    seen=true
    "$adb" exec-out screencap -p >"$tmp/shot.png" 2>/dev/null || true
    if [ -s "$tmp/shot.png" ] && probe_frame_ok "$tmp/shot.png"; then
      rendered=true
      break
    fi
  fi
  sleep 1
done

if [ "$seen" != true ]; then
  dump_app_log
  dump_logcat
  echo "android-probe: the app is not running" >&2
  exit 1
fi
if [ "$rendered" != true ]; then
  dump_frame_stats "$tmp/shot.png"
  dump_app_log
  echo "android-probe: focus: $(adb_shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' | tr '\n' ' ')" >&2
  echo "android-probe: resumed: $(adb_shell dumpsys activity activities | grep -E 'mResumedActivity' | tail -n 1)" >&2
  echo "android-probe: power: $(adb_shell dumpsys power | grep -E 'mWakefulness|Display Power' | tr '\n' ' ')" >&2
  dump_logcat
  echo "android-probe: the probe frame is not the expected color pattern" >&2
  exit 1
fi
if ! check_no_crash; then
  dump_logcat
  exit 1
fi

echo "android-probe: the probe rendered"

size="$(adb_shell wm size | grep -E 'size:' | tail -n 1 | awk -F': ' '{print $NF}')"
case "$size" in
  *x*) ;;
  *) size=1080x2340 ;;
esac
width="${size%x*}"
height="${size#*x}"
echo "android-probe: tapping ${width}x${height}"
"$adb" shell input tap "$((width / 2))" "$((height / 2))" >/dev/null
if ! wait_for_log "probe touch ok" 10; then
  dump_logcat
  echo "android-probe: the probe did not receive the tap" >&2
  exit 1
fi

echo "android-probe: pressing back for Escape"
"$adb" shell input keyevent KEYCODE_BACK >/dev/null
if ! wait_for_log "probe escape ok" 10; then
  dump_logcat
  echo "android-probe: the probe did not receive Escape from Back" >&2
  exit 1
fi
if ! app_running; then
  dump_logcat
  echo "android-probe: Back ended the app in Escape mode" >&2
  exit 1
fi

echo "android-probe: pausing and resuming"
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
  echo "android-probe: the app did not resume" >&2
  exit 1
fi
sleep 1
"$adb" exec-out screencap -p >"$tmp/resume.png" 2>/dev/null || true
if [ ! -s "$tmp/resume.png" ] || ! probe_frame_ok "$tmp/resume.png"; then
  dump_frame_stats "$tmp/resume.png"
  dump_app_log
  dump_logcat
  echo "android-probe: the probe did not render after resume" >&2
  exit 1
fi
if ! check_no_crash; then
  dump_logcat
  exit 1
fi

echo "android-probe: pressing back to quit"
"$adb" shell input keyevent KEYCODE_BACK >/dev/null
if ! wait_for_log "probe quit ok" 10; then
  dump_logcat
  echo "android-probe: the probe did not receive the second Escape" >&2
  exit 1
fi
exited=false
for _ in $(seq 1 15); do
  if ! app_running; then
    exited=true
    break
  fi
  sleep 1
done
if [ "$exited" != true ]; then
  dump_logcat
  echo "android-probe: the app did not quit after the second Escape" >&2
  exit 1
fi
if ! wait_for_log "probe shutdown ok" 5; then
  dump_logcat
  echo "android-probe: the probe did not shut down cleanly" >&2
  exit 1
fi
if ! check_no_crash; then
  dump_logcat
  exit 1
fi

if "$adb" logcat -d -v brief 2>/dev/null | grep -Fq "allocations not freed"; then
  "$adb" logcat -d -v brief 2>/dev/null | grep -A 8 "allocations not freed" >&2
  echo "android-probe: the debug build reported leaked allocations" >&2
  exit 1
fi

"$adb" shell am force-stop "$package" >/dev/null 2>&1 || true
echo "android-probe: assets, saves, audio, touch, back modes, render, and shutdown ok"
