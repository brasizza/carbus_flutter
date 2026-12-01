# Changelog

## 0.2.0 - 2026-11-30

- **Engine coolant temperature (experimental)**: `CarTelemetry.coolantTempRaw` carries the
  raw bytes of the undocumented `ID_WATER_TEMPERATURE` (`READONLY_INFO / 100`) and
  `coolantTempC([CoolantDecoding])` decodes them (default °C + 40). `CarbusMock.setCoolantTemp`.

- **Speed (experimental)**: on a moving Jaecoo 7 the single read of `READONLY_INFO / 0` stayed
  at 0. `CarTelemetry` now carries the raw bytes of three candidates (`speedRaw`,
  `speedGaugeRaw` for the undocumented `ID_SPEED_GAUGE_DISPLAY` = 119, `displaySpeedRaw`) and
  `speedFrom(SpeedSource)` decodes them (1 byte, 2 bytes, 2 bytes in tenths, or `auto`).

- **Instrument cluster**: `CarbusCluster.displays()`, `show(activity:, displayId:, args:)` and
  `hide()`. `show` sends jconfig-carbus's `ClusterNavigation` signal (head unit) and starts the
  given activity on the cluster display; on the emulator it uses a secondary display. This is
  the first thing in the plugin that writes to the car (display signals only).
- **Driver assist state** in `CarTelemetry`: `aebOn`, `fcwLevel`, `laneDepartureWarningOn`,
  `emergencyLaneKeepingOn`, `laneDeparturePreventionOn`, `autoHoldOn` and `adasDetected`
  (at least one function on: a car without ADAS reads like one with everything off).
- Mock: seeded with ADAS on; `CarbusMock.setAdas(false)` simulates a car without it, plus
  per-function setters.

## 0.1.0 - 2026-11-30

First version. Read-only.

- `Carbus.initialize()` with `auto`, `mock` and `headUnit` modes; `auto` uses the mock on an
  emulator or when the head unit's CAR_INFO service does not connect in time.
- `Carbus.telemetry()` stream and `Carbus.read()` snapshot: speed, gear, power mode,
  handbrake, fuel and electric range, fuel level, odometer, battery SoC and health, drive
  mode, energy-flow mode, regeneration level, cabin, passenger and outside temperature, fan,
  climate power and recirculation.
- `Carbus.readItem()` / `readItems()` for raw CAR_INFO reads.
- Mock car seeded as a parked PHEV, driven from Dart with `CarbusMock`.
- Example app: dark dashboard, driving simulator and `tool/deploy_headunit.sh` for installing
  on the head unit (whose adbd blocks `adb install`).
- `CarbusStatus.vendorClientBundled`: detects an APK without jconfig-carbus's `vdbus-client`
  (the head unit has no copy of it). `auto` falls back to the mock, `headUnit` fails with
  `VENDOR_CLIENT_MISSING`, and the deploy script refuses such an APK.
- `Carbus.initialize(allowMockFallback:)`: in release builds `auto` no longer falls back to the
  mock on a real device (default `!kReleaseMode`); the app gets `connected: false` instead of
  simulated numbers. The emulator still gets the mock.
- Built on jconfig-carbus 0.2.0.
