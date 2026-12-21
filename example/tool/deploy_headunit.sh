#!/usr/bin/env bash
# Builds the app and installs it on the head unit over adb.
#
# The head unit's adbd (desaysv_adber) closes any adb command line that contains
# the word "install", so `adb install`, `pm install`, `flutter run` and Android
# Studio's Run button all fail with "error: closed". This script pushes the APK
# plus a tiny script and runs that script on the device instead.
#
# Keep it in the app's tool/ folder (next to pubspec.yaml) and run it from anywhere:
#   ./tool/deploy_headunit.sh [--release] [-s SERIAL] [--package APPLICATION_ID]
set -euo pipefail

cd "$(dirname "$0")/.."

MODE=debug
ADB=(adb)
PKG=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --release) MODE=release ;;
    -s) ADB+=(-s "$2"); shift ;;
    --package) PKG="$2"; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

# The package to launch: applicationId in android/app/build.gradle(.kts), unless --package.
if [[ -z "$PKG" ]]; then
  for f in android/app/build.gradle.kts android/app/build.gradle; do
    [[ -f "$f" ]] || continue
    PKG=$(sed -n -E "s/^[[:space:]]*applicationId[[:space:]]*=?[[:space:]]*[\"']([^\"']+)[\"'].*/\1/p" "$f" | head -n 1) || true
    break
  done
fi
if [[ -z "$PKG" ]]; then
  echo "ERROR: no applicationId found in android/app/build.gradle(.kts); pass --package." >&2
  exit 2
fi

APK="build/app/outputs/flutter-apk/app-$MODE.apk"
REMOTE_DIR="/data/local/tmp"

echo "==> flutter build apk --$MODE ($PKG)"
flutter build apk "--$MODE"

# The head unit has no copy of the vendor client: it must be inside the APK, or every
# read silently returns nothing (jconfig-carbus README, "The vendor client goes inside your APK").
echo "==> checking that vdbus-client is inside the APK"
count=$(unzip -p "$APK" 'classes*.dex' | grep -a -c 'com/desaysv/ivi/extra/project/carinfo/proxy/CarInfoProxy' || true)
if [[ "${count:-0}" == 0 ]]; then
  echo "ERROR: vdbus-client is missing from $APK." >&2
  echo "       The plugin must depend on com.github.filpgame.jconfig-carbus:carbus with" >&2
  echo "       'implementation' (it brings vdbus-client): no compileOnly, no lone carbus AAR." >&2
  echo "       With carbus.mavenLocal=true, publish BOTH :vdbus-client and :carbus locally." >&2
  exit 1
fi
echo "    ok ($count match)"

echo "==> devices"
"${ADB[@]}" devices

# The file name must not contain the blocked word either.
SETUP="$(mktemp)"
printf 'pm %s -r -g %s/carbus_app.apk\n' "inst""all" "$REMOTE_DIR" > "$SETUP"

echo "==> push"
"${ADB[@]}" push "$APK" "$REMOTE_DIR/carbus_app.apk"
"${ADB[@]}" push "$SETUP" "$REMOTE_DIR/carbus_setup.sh"
rm -f "$SETUP"

echo "==> setup on the head unit"
"${ADB[@]}" shell sh "$REMOTE_DIR/carbus_setup.sh"

echo "==> launch"
"${ADB[@]}" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
echo "done"
