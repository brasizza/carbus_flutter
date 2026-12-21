# carbus_flutter

🇺🇸 **English** · [🇧🇷 Português](README.pt-BR.md)

Flutter plugin that reads live data from the **Desay SV head unit** used in Chery-group cars
(Jaecoo 7, Tiggo 7/8/9, Omoda 5/E5 and siblings): speed, gear, battery, range, drive mode,
energy flow and climate, as a typed Dart stream. It ships with a **mock car** so you can build
the whole UI on the Android Studio emulator.

It is a thin bridge over [jconfig-carbus](https://github.com/filpgame/jconfig-carbus), the
Kotlin library that knows the head unit's protocol (VDBus + CAR_INFO). Item ids, decoders and
the mock all come from that library.

> **Not affiliated** with Desay SV, Chery, Jaecoo or Omoda. The names only identify the
> hardware. **Version 0.1 is read-only**: nothing in this plugin writes to the real car.

## Features

- `Carbus.telemetry()`: a `Stream<CarTelemetry>` polled on a background thread.
- `Carbus.read()`: one snapshot. `Carbus.readItem()` / `readItems()`: raw CAR_INFO reads.
- Three modes: `auto` (head unit, or mock on an emulator or when the head unit does not
  answer), `mock` and `headUnit`.
- `CarbusMock`: drive the simulated car from Dart (gear, speed, battery, climate…).
- Example app: a dark dashboard with a driving simulator.

## Requirements

| | |
|---|---|
| Flutter | 3.32 or newer |
| Android `minSdk` | 27 (jconfig-carbus) |
| Android `compileSdk` | 36 |
| Kotlin Gradle plugin in the app | **2.3.x** (jconfig-carbus is compiled with Kotlin 2.3) |
| Platforms | Android only (the head unit runs Android) |

## Setup

### 1. jconfig-carbus comes from JitPack

The Android side depends on `com.github.filpgame.jconfig-carbus:carbus`, which
[JitPack](https://jitpack.io/#filpgame/jconfig-carbus) serves. There is nothing to install:
the plugin adds JitPack to the build, restricted to that one group.

If your app uses `dependencyResolutionManagement` with `FAIL_ON_PROJECT_REPOS`, the plugin
cannot add it: declare it in `android/settings.gradle.kts` yourself.

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io") {
            content { includeGroup("com.github.filpgame.jconfig-carbus") }
        }
    }
}
```

#### The vendor client goes inside your APK

The head unit does not offer its client library to apps: there is nothing on the car to link
against, so the APK has to carry `vdbus-client` itself
([jconfig-carbus README](https://github.com/filpgame/jconfig-carbus#the-vendor-client-goes-inside-your-apk)).
This plugin takes care of it:

- it depends on `carbus` with `implementation`, and `carbus` brings `vdbus-client` as an `api`
  dependency, so both end up in your APK;
- `vdbus-client`'s R8 rules (`-keep class com.desaysv.** { *; }`) come with its AAR, so release
  builds keep the class names the head unit unmarshals by;
- at runtime the plugin checks for the vendor class: `CarbusStatus.vendorClientBundled` is false
  when it is missing, `auto` falls back to the mock and `headUnit` fails with
  `VENDOR_CLIENT_MISSING` instead of silently reading zeros;
- the deploy script ([Installing on the head unit](#installing-on-the-head-unit)) refuses to
  install an APK without it.

What you must do: keep the Maven dependency, and do not replace it with a lone `carbus` AAR
(a file dependency does not bring `vdbus-client`). To check an APK by hand:

```bash
unzip -p build/app/outputs/flutter-apk/app-release.apk 'classes*.dex' \
  | grep -a -c 'com/desaysv/ivi/extra/project/carinfo/proxy/CarInfoProxy'   # 0 = missing
```

The plugin uses jconfig-carbus **0.4.0**. To use another
[release](https://github.com/filpgame/jconfig-carbus/releases), set it in your app's
`android/gradle.properties`:

```properties
carbus.version=0.4.0
```

### 2. Add the plugin

```bash
flutter pub add carbus_flutter
```

To try the unreleased code, depend on the repository instead
(`git: https://github.com/brasizza/carbus_flutter`); to work on the plugin itself, use
`path: ../carbus_flutter`.

### 3. Android configuration of the app

`android/app/build.gradle.kts`:

```kotlin
defaultConfig {
    minSdk = 27
}
```

`android/settings.gradle.kts`:

```kotlin
id("org.jetbrains.kotlin.android") version "2.3.20" apply false
```

## Usage

```dart
import 'package:carbus_flutter/carbus_flutter.dart';

final status = await Carbus.initialize();       // CarbusMode.auto
if (status.fellBackToMock) {
  // The head unit did not answer: the numbers below are fake. Say so in the UI.
}

Carbus.telemetry(interval: const Duration(milliseconds: 250)).listen((t) {
  print('${t.speedKmh} km/h, gear ${t.gear.label}, battery ${t.batterySoc}%');
});

// One snapshot
final t = await Carbus.read();
if (t.isParked) { /* show the fancy stuff only in P */ }

// Raw CAR_INFO read (ids: docs/carinfo-items.md in jconfig-carbus)
final soc = await Carbus.readItem(CarModules.newEnergy, NewEnergyItems.batterySoc);
```

### Modes

| Mode | Behaviour |
|---|---|
| `CarbusMode.auto` (default) | Emulator → mock. Real device → waits `connectTimeout` (3 s) for the head unit's CAR_INFO service; falls back to the mock if it does not connect (`status.fellBackToMock`). |
| `CarbusMode.mock` | Always the mock: a parked PHEV (P, 0 km/h, 80 %, 22 °C). |
| `CarbusMode.headUnit` | Always the real proxy, even before it connects (`status.connected`). |

### Simulating on the emulator

```dart
await Carbus.initialize(mode: CarbusMode.mock);
await CarbusMock.setGear(Gear.d);
await CarbusMock.setSpeed(60);
await CarbusMock.setEnergyFlowMode(13);   // regenerative braking
await CarbusMock.reset();                  // back to the parked car
```

On the real head unit every mock call fails with `PlatformException(NOT_MOCK)`.

### Release builds never show simulated data

In a release build `auto` does **not** fall back to the mock on a real device: if the head unit
does not answer, the status says `connected: false` and the readings stay empty, instead of
showing fake numbers in a real car. The emulator still gets the mock. Override with
`Carbus.initialize(allowMockFallback: true)` (or `false` in debug to test the real behaviour).

For the strictest setup, ask for the head unit explicitly in release:

```dart
await Carbus.initialize(mode: kReleaseMode ? CarbusMode.headUnit : CarbusMode.auto);
```

### `CarTelemetry`

| Field | Source | Notes |
|---|---|---|
| `speedKmh` | READONLY_INFO 0 | single read; stayed at 0 on a moving Jaecoo 7, see below |
| `speedRaw`, `speedGaugeRaw`, `displaySpeedRaw` | READONLY_INFO 0, READONLY_INFO 119, NEW_ENERGY 9 | raw bytes, for `speedFrom` |
| `gear` | READONLY_INFO 26 | P and D confirmed on the car; R and N inferred |
| `powerMode` / `isPowerOn` | READONLY_INFO 13 | only 4 (on) is confirmed |
| `handbrakeApplied` | READONLY_INFO 75 | |
| `engineRunning` | READONLY_INFO 74 | 1 = combustion engine running; unverified |
| `fuelRangeKm`, `fuelPercent`, `odometerKm` | READONLY_INFO 72, 68, 71 | byte arrays decoded by jconfig-carbus |
| `batterySoc`, `batteryHealth` | NEW_ENERGY 10, 25 | driver-facing SoC (not item 44) |
| `electricRangeKm` | NEW_ENERGY 42 | |
| `driveMode` | NEW_ENERGY 4 | Eco / Normal / Sport |
| `energyFlowMode` | NEW_ENERGY 8 | 0..20, see `EnergyFlowIds` |
| `regenLevel` | NEW_ENERGY 37 | |
| `cabinTempC`, `passengerTempC` | HVAC 10, 13 | 15 = LO, 31 = HI (`cabinTempLabel`) |
| `outsideTempC` | HVAC 19 | not yet measured on a car |
| `fanLevel`, `climateOn`, `recirculation` | HVAC 12, 18, 8 | |
| `coolantTempRaw` / `coolantTempC()` | READONLY_INFO 100 | engine coolant, undocumented; see below |

`null` means the read failed or the car does not report the item. How sure each mapping is
lives in jconfig-carbus's `docs/carinfo-items.md`.

#### Powertrain

A car without a traction battery still answers the `NEW_ENERGY` items, with values that mean
nothing: a combustion-only Omoda reads energy-flow mode 1 ("charger connected") when parked
and SoC 255 at start. The plugin cannot decode the powertrain from the head unit's
configuration yet, so `PowertrainGuess` takes a car that reports an electric range as a
plug-in and anything else as combustion; a hybrid without a plug cannot be told apart from
here. Let the user correct it:

```dart
final guess = PowertrainGuess();
final powertrain = userChoice ?? guess.feed(t); // Powertrain.combustion / hybrid / plugIn
if (powertrain.hasTractionBattery) { /* SoC, regen, energy flow */ }
if (powertrain.canPlugIn) { /* charging from the grid */ }
```

`batterySoc` and `batteryHealth` outside 0..100 are `null`.

#### Engine coolant temperature (experimental)

`READONLY_INFO / 100` (`ID_WATER_TEMPERATURE`) is not documented. The head unit passes most
CAN signals through unchanged, so `coolantTempC()` assumes the usual engine encoding, °C + 40.
Other candidates are in `CoolantDecoding`. To check on the car: with the engine cold (parked
for hours) the coolant is close to the outside temperature; after about 20 minutes with the
combustion engine running it sits around 85–100 °C. On a hybrid driving in EV mode the
engine may stay cold.

#### Speed (experimental)

On a moving Jaecoo 7 the single read of `READONLY_INFO / 0` stayed at 0. Like the ranges, the
value probably comes as several bytes, and a single read returns only the first one. Until the
right item and encoding are confirmed, read it through a `SpeedSource`:

```dart
final kmh = t.speedFrom(SpeedSource.auto); // or carSpeed16, gauge16, gauge16Tenths...
```

`auto` takes the first plausible value (1–260 km/h) of `READONLY_INFO 119`
(`ID_SPEED_GAUGE_DISPLAY`, undocumented) and then `READONLY_INFO 0`, both read big-endian,
and falls back to `speedKmh`. To find the right one, show the raw arrays and the decoded
candidates while a passenger compares them with the car's own speed.

## Driver assist (ADAS)

`CarTelemetry` carries the **settings** of the assist functions (`aebOn`, `fcwLevel`,
`laneDepartureWarningOn`, `laneDeparturePreventionOn`, `emergencyLaneKeepingOn`, `autoHoldOn`),
not live ADAS data such as a car ahead. A car without the ADAS package reads every switch as
0, which is also what "off" reads; `adasDetected` is true when at least one function is on.
Let users force the ADAS section on or off when it matters.

## Instrument cluster

Put a screen of your app on the cluster's navigation area:

```kotlin
// android/app/src/main/kotlin/.../ClusterActivity.kt
class ClusterActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName() = "clusterMain"
}
```

```xml
<!-- AndroidManifest.xml -->
<activity android:name=".ClusterActivity" android:exported="false"
    android:launchMode="singleInstance" android:taskAffinity=".cluster"
    android:theme="@style/NormalTheme" android:resizeableActivity="true"
    android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|density|uiMode"
    android:hardwareAccelerated="true" />
```

```dart
// lib/main.dart
@pragma('vm:entry-point')
void clusterMain(List<String> args) => runApp(MyClusterScreen(args));

// from the normal app:
final displays = await CarbusCluster.displays();
await CarbusCluster.show(activity: 'com.example.app.ClusterActivity', args: ['dark']);
await CarbusCluster.hide();
```

`show` sends the `ClusterNavigation` signal on the head unit, then starts the activity on the
cluster display (the first non-default display named like a cluster, or one you pick). On the
emulator, add a secondary display in Extended controls > Displays. Not verified on a car yet:
if the display refuses the window you get `LAUNCH_DENIED`.

## Installing on the head unit

The head unit's adbd closes any adb command line that contains the word `install`, so
`adb install`, `pm install`, `flutter run` and Android Studio's **Run** button fail with
`error: closed`. The way around it is to keep the word off the adb command line:

1. `adb push` the APK to `/data/local/tmp`;
2. push a one-line script that runs `pm install` on it (the word travels inside the file);
3. run that script with `adb shell sh`.

The script below does all of it. Save it in your app as `tool/deploy_headunit.sh`, next to
`pubspec.yaml`, and make it executable (`chmod +x tool/deploy_headunit.sh`). It is the same
file as [example/tool/deploy_headunit.sh](example/tool/deploy_headunit.sh), and it needs
bash, `unzip` and `adb` on the PATH.

<details>
<summary><code>tool/deploy_headunit.sh</code></summary>

```bash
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
```

</details>

Connect the head unit with a USB-A data cable, accept USB debugging on its screen, and check
that adb sees it:

```bash
adb devices      # the head unit must be listed as "device", not "unauthorized"
```

Then, from the app's folder:

```bash
./tool/deploy_headunit.sh                  # debug build
./tool/deploy_headunit.sh --release        # release build
./tool/deploy_headunit.sh -s SERIAL        # pick the head unit when several devices are connected
./tool/deploy_headunit.sh --package ID     # when applicationId is not written in build.gradle(.kts)
```

In order, it:

1. runs `flutter build apk`;
2. checks that `vdbus-client` is inside the APK, and stops if it is not;
3. pushes the APK and the install script to `/data/local/tmp`;
4. installs with `pm install -r -g` (`-r` keeps the app's data, `-g` grants its runtime
   permissions);
5. opens the app.

The package name comes from `applicationId` in `android/app/build.gradle.kts` (or
`build.gradle`). Flavors are not handled: adapt `APK` and pass `--package`. Dart's `print`
output shows up in `adb logcat -s flutter`.

## Safety

- Anything distracting (animations, games, settings screens) should only run with
  `telemetry.isParked`.
- This version never writes to the car. When writes arrive they will be gated on gear and
  speed by default; climate, EPB and ADAS items affect the real car.

## How it works

```
Dart (Carbus) ──MethodChannel / EventChannel──> CarbusFlutterPlugin (Kotlin)
                                                  ├─ CarInfoProxy  (head unit, jconfig-carbus)
                                                  └─ MockCarBus    (emulator, jconfig-carbus)
```

The vendor proxy is initialised on the main thread; every read runs on one background thread
and results return on the main thread. The CAR_INFO proxy has no subscribe, so telemetry is
polled (default 500 ms, minimum 100 ms).

## Developing against a local jconfig-carbus

To try a change in jconfig-carbus before it is released, publish it to `~/.m2` under a
version JitPack does not have (JDK 21, the library's build needs it):

```bash
cd jconfig-carbus
./gradlew --no-parallel -PVERSION_NAME=0.5.0-local \
  :vdbus-client:publishToMavenLocal :carbus:publishToMavenLocal
```

then point the app at it in `android/gradle.properties` (the example's is
`example/android/gradle.properties`):

```properties
carbus.version=0.5.0-local
carbus.mavenLocal=true
```

`carbus.mavenLocal` puts `~/.m2` ahead of every repository, for the jconfig-carbus group only.
It is off by default, so a forgotten local copy never shadows a JitPack release. Turn it off
again, and go back to a released version, before you commit.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE), which credits
jconfig-carbus by Felipe Rodrigues.
