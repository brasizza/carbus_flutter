import 'car_items.dart';
import 'carbus.dart';
import 'enums.dart';

/// Typed helpers to drive the mock car from Dart (emulator, demos, widget
/// tests on a device). Every call throws `NOT_MOCK` on the real head unit.
///
/// ```dart
/// await CarbusMock.setGear(Gear.d);
/// await CarbusMock.setSpeed(60);
/// ```
abstract final class CarbusMock {
  static Future<void> setGear(Gear gear) => Carbus.setMockItem(
    CarModules.readOnlyInfo,
    ReadOnlyItems.gear,
    gear.code ?? 0,
  );

  static Future<void> setSpeed(int kmh) => Carbus.setMockItem(
    CarModules.readOnlyInfo,
    ReadOnlyItems.speed,
    kmh.clamp(0, 250),
  );

  static Future<void> setHandbrake(bool applied) => Carbus.setMockItem(
    CarModules.readOnlyInfo,
    ReadOnlyItems.handbrake,
    applied ? 1 : 0,
  );

  static Future<void> setPowerOn(bool on) => Carbus.setMockItem(
    CarModules.readOnlyInfo,
    ReadOnlyItems.powerMode,
    on ? 4 : 0,
  );

  static Future<void> setFuelRangeKm(int km) => Carbus.setMockItems(
    CarModules.readOnlyInfo,
    ReadOnlyItems.fuelRange,
    _be16(km),
  );

  /// Fuel level in percent (stored in tenths, as the car sends it).
  static Future<void> setFuelPercent(int percent) => Carbus.setMockItems(
    CarModules.readOnlyInfo,
    ReadOnlyItems.fuelPercent,
    _be16(percent.clamp(0, 100) * 10),
  );

  static Future<void> setBatterySoc(int percent) => Carbus.setMockItem(
    CarModules.newEnergy,
    NewEnergyItems.batterySoc,
    percent.clamp(0, 100),
  );

  static Future<void> setElectricRangeKm(int km) => Carbus.setMockItems(
    CarModules.newEnergy,
    NewEnergyItems.electricRange,
    _be16(km),
  );

  static Future<void> setDriveMode(DriveMode mode) => Carbus.setMockItem(
    CarModules.newEnergy,
    NewEnergyItems.driveMode,
    mode.code ?? 1,
  );

  /// 0..20, see `EnergyFlowIds` in jconfig-carbus.
  static Future<void> setEnergyFlowMode(int mode) =>
      Carbus.setMockItem(CarModules.newEnergy, NewEnergyItems.energyFlow, mode);

  /// The mock translates the command into the status the car reports back.
  static Future<void> setRegenLevel(RegenLevel level) => Carbus.setMockItem(
    CarModules.newEnergy,
    NewEnergyItems.regenLevel,
    level.command,
  );

  /// 15 = LO, 31 = HI.
  static Future<void> setCabinTemp(int celsius) => Carbus.setMockItem(
    CarModules.hvac,
    HvacItems.driverTemp,
    celsius.clamp(15, 31) - 15,
  );

  /// Engine coolant, written as °C + 40 ([CoolantDecoding.offset40]).
  static Future<void> setCoolantTemp(int celsius) => Carbus.setMockItem(
    CarModules.readOnlyInfo,
    ReadOnlyItems.coolantTemp,
    (celsius + 40).clamp(0, 255),
  );

  static Future<void> setOutsideTemp(int celsius) => Carbus.setMockItem(
    CarModules.hvac,
    HvacItems.outsideTemp,
    (celsius + 55) * 2,
  );

  static Future<void> setFanLevel(int level) => Carbus.setMockItem(
    CarModules.hvac,
    HvacItems.fanLevel,
    level.clamp(1, 10),
  );

  static Future<void> setClimateOn(bool on) =>
      Carbus.setMockItem(CarModules.hvac, HvacItems.power, on ? 1 : 2);

  /// A car with or without the ADAS package (functions on / every switch reading 0).
  static Future<void> setAdas(bool present) => Carbus.setMockAdas(present);

  static Future<void> setAeb(bool on) => Carbus.setMockItem(
    CarModules.carSetting,
    CarSettingItems.aeb,
    on ? 1 : 0,
  );

  static Future<void> setLaneDepartureWarning(bool on) => Carbus.setMockItem(
    CarModules.carSetting,
    CarSettingItems.laneDepartureWarning,
    on ? 1 : 0,
  );

  static Future<void> setLaneDeparturePrevention(bool on) => Carbus.setMockItem(
    CarModules.carSetting,
    CarSettingItems.laneDeparturePrevention,
    on ? 1 : 0,
  );

  static Future<void> setAutoHold(bool on) => Carbus.setMockItem(
    CarModules.carSetting,
    CarSettingItems.autoHold,
    on ? 1 : 0,
  );

  static Future<void> setFcw(FcwLevel level) => Carbus.setMockItems(
    CarModules.carSetting,
    CarSettingItems.fcw,
    switch (level) {
      FcwLevel.off => [2, 1],
      FcwLevel.near => [1, 2],
      FcwLevel.standard => [1, 1],
      FcwLevel.far => [1, 3],
    },
  );

  static Future<void> reset() => Carbus.resetMock();

  static List<int> _be16(int value) => [(value >> 8) & 0xFF, value & 0xFF];
}
