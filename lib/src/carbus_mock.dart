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
      CarModules.readOnlyInfo, ReadOnlyItems.gear, gear.code ?? 0);

  static Future<void> setSpeed(int kmh) => Carbus.setMockItem(
      CarModules.readOnlyInfo, ReadOnlyItems.speed, kmh.clamp(0, 250));

  static Future<void> setHandbrake(bool applied) => Carbus.setMockItem(
      CarModules.readOnlyInfo, ReadOnlyItems.handbrake, applied ? 1 : 0);

  static Future<void> setPowerOn(bool on) => Carbus.setMockItem(
      CarModules.readOnlyInfo, ReadOnlyItems.powerMode, on ? 4 : 0);

  static Future<void> setFuelRangeKm(int km) => Carbus.setMockItems(
      CarModules.readOnlyInfo, ReadOnlyItems.fuelRange, _be16(km));

  /// Fuel level in percent (stored in tenths, as the car sends it).
  static Future<void> setFuelPercent(int percent) => Carbus.setMockItems(
      CarModules.readOnlyInfo,
      ReadOnlyItems.fuelPercent,
      _be16(percent.clamp(0, 100) * 10));

  static Future<void> setBatterySoc(int percent) => Carbus.setMockItem(
      CarModules.newEnergy, NewEnergyItems.batterySoc, percent.clamp(0, 100));

  static Future<void> setElectricRangeKm(int km) => Carbus.setMockItems(
      CarModules.newEnergy, NewEnergyItems.electricRange, _be16(km));

  static Future<void> setDriveMode(DriveMode mode) => Carbus.setMockItem(
      CarModules.newEnergy, NewEnergyItems.driveMode, mode.code ?? 1);

  /// 0..20, see `EnergyFlowIds` in jconfig-carbus.
  static Future<void> setEnergyFlowMode(int mode) => Carbus.setMockItem(
      CarModules.newEnergy, NewEnergyItems.energyFlow, mode);

  /// The mock translates the command into the status the car reports back.
  static Future<void> setRegenLevel(RegenLevel level) => Carbus.setMockItem(
      CarModules.newEnergy, NewEnergyItems.regenLevel, level.command);

  /// 15 = LO, 31 = HI.
  static Future<void> setCabinTemp(int celsius) => Carbus.setMockItem(
      CarModules.hvac, HvacItems.driverTemp, celsius.clamp(15, 31) - 15);

  static Future<void> setOutsideTemp(int celsius) => Carbus.setMockItem(
      CarModules.hvac, HvacItems.outsideTemp, (celsius + 55) * 2);

  static Future<void> setFanLevel(int level) => Carbus.setMockItem(
      CarModules.hvac, HvacItems.fanLevel, level.clamp(1, 10));

  static Future<void> setClimateOn(bool on) =>
      Carbus.setMockItem(CarModules.hvac, HvacItems.power, on ? 1 : 2);

  static Future<void> reset() => Carbus.resetMock();

  static List<int> _be16(int value) => [(value >> 8) & 0xFF, value & 0xFF];
}
