#!/bin/bash
# Takes the App Store screenshots on the two device sizes Apple requires (6.9" iPhone, 13" iPad) and saves them in
# Frontend/app/ios/fastlane/screenshots/en-US/, where the "Release iOS" workflow uploads them from. Run on a Mac with
# Xcode's iOS platform installed, after any change the screenshots should show:
#
#   Setup/release_scripts/app_store_screenshots.sh
#
# Uses the live server for the library and scores (SERVER_URL below), and skips the sign-in page.
set -euo pipefail
here="$(cd "$(dirname "$0")/../.." && pwd)"  # repo root (this file is in Setup/release_scripts/)
out="$here/Frontend/app/ios/fastlane/screenshots/en-US"
server="${SERVER_URL:-https://hu-accompany-u4wd4ohuga-uc.a.run.app}"
runtime="$(xcrun simctl list runtimes | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9-]+' | tail -1)"
[ -n "$runtime" ] || { echo "error: no iOS simulator runtime; run: xcodebuild -downloadPlatform iOS" >&2; exit 1; }

mkdir -p "$out"
# The server and its database sleep when idle; wake them, or the first search outlasts the app's timeout.
curl -s -o /dev/null --max-time 60 "$server/api/scores/search?q=bach&limit=1" || true
# name shown in the file names | simulator device type
for device in "iphone69|com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max" \
              "ipad13|com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-16GB"; do
  label="${device%%|*}" type="${device##*|}"
  sim="Accompanist screenshots $label"
  udid="$(xcrun simctl list devices | grep "$sim (" | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  [ -n "$udid" ] || udid="$(xcrun simctl create "$sim" "$type" "$runtime")"
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" >/dev/null
  # The status bar Apple's own screenshots use.
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 \
    --batteryState charged --batteryLevel 100
  shots="$(mktemp -d)"
  (cd "$here/Frontend/app" && SCREENSHOT_DIR="$shots" flutter drive \
    --driver=test_driver/screenshots.dart --target=integration_test/app_store_screenshots_test.dart \
    -d "$udid" --dart-define=SERVER_URL="$server" --dart-define=LOGIN_REQUIRED=false)
  for f in "$shots"/*.png; do cp "$f" "$out/${label}_$(basename "$f")"; done
  rm -rf "$shots"
  xcrun simctl shutdown "$udid" || true
  echo "$label: $(ls "$out" | grep -c "^${label}_") screenshots"
done
echo "saved in $out"
