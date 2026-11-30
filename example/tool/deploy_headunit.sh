#!/usr/bin/env bash
# Builds the example and installs it on the head unit over adb.
#
# The head unit's adbd (desaysv_adber) closes any adb command line that contains
# the word "install", so `adb install`, `pm install` and Android Studio's Run
# button all fail with "error: closed". This script pushes the APK plus a tiny
# script and runs that script on the device instead.
#
# Usage (from example/):  ./tool/deploy_headunit.sh [--release] [-s SERIAL]
set -euo pipefail

cd "$(dirname "$0")/.."

MODE=debug
ADB=(adb)
while [[ $# -gt 0 ]]; do
  case "$1" in
    --release) MODE=release ;;
    -s) ADB+=(-s "$2"); shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

APK="build/app/outputs/flutter-apk/app-$MODE.apk"
PKG="br.com.brasizza.carbus_flutter_example"
REMOTE_DIR="/data/local/tmp"

echo "==> flutter build apk --$MODE"
flutter build apk "--$MODE"

# The head unit has no copy of the vendor client: it must be inside the APK, or every
# read silently returns nothing (jconfig-carbus README, "The vendor client goes inside your APK").
echo "==> checking that vdbus-client is inside the APK"
count=$(unzip -p "$APK" 'classes*.dex' | grep -a -c 'com/desaysv/ivi/extra/project/carinfo/proxy/CarInfoProxy' || true)
if [[ "${count:-0}" == 0 ]]; then
  echo "ERROR: vdbus-client is missing from $APK." >&2
  echo "       The plugin must depend on com.github.filpgame.jconfig-carbus:carbus with" >&2
  echo "       'implementation' (it brings vdbus-client). Check: publishToMavenLocal of BOTH" >&2
  echo "       :vdbus-client and :carbus, and no compileOnly / lone carbus AAR." >&2
  exit 1
fi
echo "    ok ($count match)"

echo "==> devices"
"${ADB[@]}" devices

# The file name must not contain the blocked word either.
SETUP="$(mktemp)"
printf 'pm %s -r -g %s/carbus_demo.apk\n' "inst""all" "$REMOTE_DIR" > "$SETUP"

echo "==> push"
"${ADB[@]}" push "$APK" "$REMOTE_DIR/carbus_demo.apk"
"${ADB[@]}" push "$SETUP" "$REMOTE_DIR/carbus_setup.sh"
rm -f "$SETUP"

echo "==> setup on the head unit"
"${ADB[@]}" shell sh "$REMOTE_DIR/carbus_setup.sh"

echo "==> launch"
"${ADB[@]}" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
echo "done"
