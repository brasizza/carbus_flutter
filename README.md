# carbus_flutter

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

### 1. Make jconfig-carbus available

The Android side depends on `com.github.filpgame.jconfig-carbus:carbus`.

**While the jconfig-carbus repository is private**, publish it to your local Maven repository
(JDK 17+, the library uses AGP 9):

```bash
git clone https://github.com/filpgame/jconfig-carbus
cd jconfig-carbus
./gradlew --no-parallel :vdbus-client:publishToMavenLocal :carbus:publishToMavenLocal
```

**Once it is public**, JitPack serves it and there is nothing to do.

The plugin adds both repositories (`mavenLocal()` restricted to that group, and JitPack) to the
build. If your app uses `dependencyResolutionManagement` with `FAIL_ON_PROJECT_REPOS`, add them
there yourself (see `example/android/build.gradle.kts`).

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
- `example/tool/deploy_headunit.sh` refuses to install an APK without it.

What you must do: publish **both** modules to Maven local (the command above), and do not
replace the Maven dependency with a lone `carbus` AAR. To check an APK by hand:

```bash
unzip -p build/app/outputs/flutter-apk/app-release.apk 'classes*.dex' \
  | grep -a -c 'com/desaysv/ivi/extra/project/carinfo/proxy/CarInfoProxy'   # 0 = missing
```

To use another jconfig-carbus version, set it in `android/gradle.properties`:

```properties
carbus.version=0.2.0
```

### 2. Add the plugin

```yaml
dependencies:
  carbus_flutter:
    path: ../carbus_flutter        # or a git dependency
```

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

The head unit's adbd closes any adb command line containing the word `install`, so
`adb install`, `pm install` and Android Studio's **Run** button fail with `error: closed`.
Push the APK and run the install from a script on the device instead. The example has it ready:

```bash
cd example
./tool/deploy_headunit.sh            # debug build
./tool/deploy_headunit.sh --release
```

Connect with a USB-A data cable and accept USB debugging on the head unit first (`adb devices`).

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

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE), which credits
jconfig-carbus by Felipe Rodrigues.
