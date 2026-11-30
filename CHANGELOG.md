# Changelog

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
- Built on jconfig-carbus 0.2.0.
