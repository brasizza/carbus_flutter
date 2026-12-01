/// CAR_INFO module numbers (`VDEventCarInfo.MODULE_*` in jconfig-carbus).
///
/// Every value is addressed by a module and an item id inside it; see
/// `docs/carinfo-items.md` in jconfig-carbus for what each item means and how
/// sure the mapping is.
abstract final class CarModules {
  static const carSetting = 327681;
  static const newEnergy = 327682;
  static const hud = 327683;
  static const readOnlyInfo = 327684;
  static const externalAmplifier = 327685;
  static const cluster = 327686;
  static const avm = 327688;
  static const radar = 327689;
  static const hvac = 327690;
  static const rvc = 327691;
  static const autoParking = 327692;
  static const malfunction = 327693;
  static const ota = 327694;
  static const query = 327698;
  static const ambientLight = 327699;
  static const dvr = 327700;
  static const carComputer = 327701;
}

/// Items of [CarModules.readOnlyInfo] used by [CarTelemetry].
abstract final class ReadOnlyItems {
  /// km/h, 0 at rest.
  static const speed = 0;

  /// 4 = on (head unit awake). Other values are unconfirmed.
  static const powerMode = 13;

  /// 1 = P, 2 = R, 3 = N, 4 = D.
  static const gear = 26;

  /// Fuel level, 2 bytes big-endian in tenths of a percent (inferred).
  static const fuelPercent = 68;

  /// Odometer, 4 bytes big-endian, km.
  static const odometer = 71;

  /// Fuel (engine) range, 2 bytes big-endian, km.
  static const fuelRange = 72;

  /// 1 = applied.
  static const handbrake = 75;

  /// Engine coolant temperature (`ID_WATER_TEMPERATURE`). Undocumented: most likely
  /// °C + 40; see [CoolantDecoding].
  static const coolantTemp = 100;
}

/// Items of [CarModules.newEnergy] used by [CarTelemetry].
abstract final class NewEnergyItems {
  /// 0 = Eco, 1 = Normal, 2 = Sport.
  static const driveMode = 4;

  /// Energy-flow mode 0..20 (`EnergyFlowIds` in jconfig-carbus).
  static const energyFlow = 8;

  /// Driver-facing state of charge, %. (Item 44 is NOT the driver SoC.)
  static const batterySoc = 10;

  /// Battery health, %.
  static const batteryHealth = 25;

  /// Regeneration: write 1/2/3 (low/medium/high); reads 0 = high, 1 = medium.
  static const regenLevel = 37;

  /// Electric range, 2 bytes big-endian, km; 1023 = unavailable.
  static const electricRange = 42;
}

/// Items of [CarModules.hvac] used by [CarTelemetry].
abstract final class HvacItems {
  /// Recirculating when 0, fresh air otherwise.
  static const recirculation = 8;

  /// Driver temperature, raw + 15 = °C (raw 0 = LO).
  static const driverTemp = 10;

  /// Blower level 1..10.
  static const fanLevel = 12;

  /// Passenger temperature, same encoding as [driverTemp].
  static const passengerTemp = 13;

  /// Climate system power, 1 = on.
  static const power = 18;

  /// Outside temperature, raw = (°C + 55) × 2.
  static const outsideTemp = 19;
}

/// Driver-assist switches in [CarModules.carSetting] (`AssistIds` in jconfig-carbus).
/// Written 1 = on / 2 = off; the stock UI gates every write on ignition and speed.
abstract final class CarSettingItems {
  /// Forward collision warning: two values, `[switch, sensitivity]`.
  static const fcw = 36;

  /// Automatic emergency braking; on when 1.
  static const aeb = 37;

  /// Lane departure warning; on when 1.
  static const laneDepartureWarning = 56;

  /// Emergency lane keeping; on when 1.
  static const emergencyLaneKeeping = 107;

  /// Lane departure prevention (steers back); on when 1.
  static const laneDeparturePrevention = 108;

  /// Auto hold; on when 1 or 2.
  static const autoHold = 153;
}
