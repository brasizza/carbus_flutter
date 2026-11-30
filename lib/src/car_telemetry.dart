import 'enums.dart';

/// One snapshot of the car. A `null` field means the read failed or the car
/// does not report that item.
class CarTelemetry {
  const CarTelemetry({
    required this.timestamp,
    required this.mode,
    required this.connected,
    this.speedKmh,
    this.gear = Gear.unknown,
    this.powerMode,
    this.handbrakeApplied,
    this.fuelRangeKm,
    this.fuelPercent,
    this.odometerKm,
    this.batterySoc,
    this.batteryHealth,
    this.electricRangeKm,
    this.driveMode = DriveMode.unknown,
    this.energyFlowMode,
    this.regenLevel,
    this.cabinTempC,
    this.passengerTempC,
    this.outsideTempC,
    this.fanLevel,
    this.climateOn,
    this.recirculation,
  });

  factory CarTelemetry.fromMap(Map<Object?, Object?> map) {
    final timestampMs = _int(map['timestampMs']);
    return CarTelemetry(
      timestamp: timestampMs == null
          ? DateTime.now()
          : DateTime.fromMillisecondsSinceEpoch(timestampMs),
      mode: map['mode'] == CarbusMode.headUnit.name
          ? CarbusMode.headUnit
          : CarbusMode.mock,
      connected: map['connected'] == true,
      speedKmh: _int(map['speedKmh']),
      gear: Gear.fromCode(_int(map['gearCode'])),
      powerMode: _int(map['powerMode']),
      handbrakeApplied: _bool(map['handbrakeApplied']),
      fuelRangeKm: _int(map['fuelRangeKm']),
      fuelPercent: _int(map['fuelPercent']),
      odometerKm: _double(map['odometerKm']),
      batterySoc: _int(map['batterySoc']),
      batteryHealth: _int(map['batteryHealth']),
      electricRangeKm: _int(map['electricRangeKm']),
      driveMode: DriveMode.fromCode(_int(map['driveMode'])),
      energyFlowMode: _int(map['energyFlowMode']),
      regenLevel: RegenLevel.fromName(map['regenLevel'] as String?),
      cabinTempC: _int(map['cabinTempC']),
      passengerTempC: _int(map['passengerTempC']),
      outsideTempC: _int(map['outsideTempC']),
      fanLevel: _int(map['fanLevel']),
      climateOn: _bool(map['climateOn']),
      recirculation: _bool(map['recirculation']),
    );
  }

  final DateTime timestamp;

  /// Where this snapshot came from. Mock data is fake: say so in the UI.
  final CarbusMode mode;
  final bool connected;

  // Driving
  final int? speedKmh;
  final Gear gear;

  /// Raw `ID_CAR_POWER_MODE`; only 4 (on) is confirmed. See [isPowerOn].
  final int? powerMode;
  final bool? handbrakeApplied;
  final int? fuelRangeKm;
  final int? fuelPercent;
  final double? odometerKm;

  // Battery / hybrid
  final int? batterySoc;
  final int? batteryHealth;
  final int? electricRangeKm;
  final DriveMode driveMode;

  /// Energy-flow mode 0..20 (0 = standby, 2 = electric, 13 = regenerative
  /// braking...). See `EnergyFlowIds` in jconfig-carbus.
  final int? energyFlowMode;
  final RegenLevel? regenLevel;

  // Climate
  /// Driver temperature. 15 means LO and 31 means HI (see [cabinTempLabel]).
  final int? cabinTempC;
  final int? passengerTempC;
  final int? outsideTempC;
  final int? fanLevel;
  final bool? climateOn;
  final bool? recirculation;

  bool get isMock => mode == CarbusMode.mock;

  /// Gear P. Gate anything distracting (animations, settings) on this.
  bool get isParked => gear == Gear.p;

  bool get isPowerOn => powerMode == 4;

  /// Fuel range plus electric range, when at least one is known.
  int? get totalRangeKm {
    if (fuelRangeKm == null && electricRangeKm == null) return null;
    return (fuelRangeKm ?? 0) + (electricRangeKm ?? 0);
  }

  /// "LO", "HI" or "22°" for the driver temperature.
  String get cabinTempLabel => _tempLabel(cabinTempC);

  String get passengerTempLabel => _tempLabel(passengerTempC);

  static String _tempLabel(int? celsius) {
    if (celsius == null) return '–';
    if (celsius <= 15) return 'LO';
    if (celsius >= 31) return 'HI';
    return '$celsius°';
  }

  static int? _int(Object? value) => value is num ? value.toInt() : null;

  static double? _double(Object? value) => value is num ? value.toDouble() : null;

  static bool? _bool(Object? value) => value is bool ? value : null;

  @override
  String toString() => 'CarTelemetry(${mode.name}, speed: $speedKmh, gear: ${gear.label}, '
      'soc: $batterySoc, range: $totalRangeKm, cabin: $cabinTempLabel, outside: $outsideTempC)';
}
