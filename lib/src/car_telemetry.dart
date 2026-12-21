import 'enums.dart';

/// One snapshot of the car. A `null` field means the read failed or the car
/// does not report that item.
class CarTelemetry {
  const CarTelemetry({
    required this.timestamp,
    required this.mode,
    required this.connected,
    this.speedKmh,
    this.speedRaw = const [],
    this.speedGaugeRaw = const [],
    this.displaySpeedRaw = const [],
    this.coolantTempRaw = const [],
    this.gear = Gear.unknown,
    this.powerMode,
    this.handbrakeApplied,
    this.engineRunning,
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
    this.adasDetected = false,
    this.aebOn,
    this.fcwLevel,
    this.laneDepartureWarningOn,
    this.emergencyLaneKeepingOn,
    this.laneDeparturePreventionOn,
    this.autoHoldOn,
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
      speedRaw: _ints(map['speedRaw']),
      speedGaugeRaw: _ints(map['speedGaugeRaw']),
      displaySpeedRaw: _ints(map['displaySpeedRaw']),
      coolantTempRaw: _ints(map['coolantTempRaw']),
      gear: Gear.fromCode(_int(map['gearCode'])),
      powerMode: _int(map['powerMode']),
      handbrakeApplied: _bool(map['handbrakeApplied']),
      engineRunning: _bool(map['engineRunning']),
      fuelRangeKm: _int(map['fuelRangeKm']),
      fuelPercent: _int(map['fuelPercent']),
      odometerKm: _double(map['odometerKm']),
      // Outside 0..100 is "no value" (255 on a car without a traction battery).
      batterySoc: _percent(map['batterySoc']),
      batteryHealth: _percent(map['batteryHealth']),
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
      adasDetected: map['adasDetected'] == true,
      aebOn: _bool(map['aebOn']),
      fcwLevel: FcwLevel.fromName(map['fcwLevel'] as String?),
      laneDepartureWarningOn: _bool(map['laneDepartureWarningOn']),
      emergencyLaneKeepingOn: _bool(map['emergencyLaneKeepingOn']),
      laneDeparturePreventionOn: _bool(map['laneDeparturePreventionOn']),
      autoHoldOn: _bool(map['autoHoldOn']),
    );
  }

  final DateTime timestamp;

  /// Where this snapshot came from. Mock data is fake: say so in the UI.
  final CarbusMode mode;
  final bool connected;

  // Driving
  /// `READONLY_INFO / 0` read as a single value. May stay at 0 while moving: see
  /// [SpeedSource] and [speedFrom].
  final int? speedKmh;

  /// Raw VALUE arrays of the speed candidates (diagnostics): `READONLY_INFO / 0`,
  /// `READONLY_INFO / 119` (speed gauge display) and `NEW_ENERGY / 9`.
  final List<int> speedRaw;
  final List<int> speedGaugeRaw;
  final List<int> displaySpeedRaw;

  /// Speed decoded from [source]; see [SpeedSource]. Falls back to [speedKmh]
  /// when the source has no data (the mock, for example).
  int? speedFrom(SpeedSource source) => switch (source) {
    SpeedSource.auto => _autoSpeed(),
    SpeedSource.carSpeed => _first(speedRaw) ?? speedKmh,
    SpeedSource.carSpeed16 => _bigEndian(speedRaw) ?? speedKmh,
    SpeedSource.carSpeed16Tenths => _tenths(_bigEndian(speedRaw)) ?? speedKmh,
    SpeedSource.gauge => _first(speedGaugeRaw) ?? speedKmh,
    SpeedSource.gauge16 => _bigEndian(speedGaugeRaw) ?? speedKmh,
    SpeedSource.gauge16Tenths => _tenths(_bigEndian(speedGaugeRaw)) ?? speedKmh,
    SpeedSource.display => _first(displaySpeedRaw) ?? speedKmh,
  };

  /// Raw VALUE array of the engine coolant temperature (`READONLY_INFO / 100`).
  final List<int> coolantTempRaw;

  /// Engine coolant temperature in °C, decoded with [decoding] (EXPERIMENTAL, see
  /// [CoolantDecoding]). Null when the car does not report it.
  int? coolantTempC([CoolantDecoding decoding = CoolantDecoding.offset40]) {
    final raw = _bigEndian(coolantTempRaw);
    if (raw == null) return null;
    // all bits set = "no value" on CAN
    final allOnes = (1 << (8 * coolantTempRaw.take(4).length)) - 1;
    if (raw == allOnes) return null;
    return decoding.decode(raw);
  }

  int? _autoSpeed() {
    for (final candidate in [_bigEndian(speedGaugeRaw), _bigEndian(speedRaw)]) {
      if (candidate != null && candidate > 0 && candidate <= 260) {
        return candidate;
      }
    }
    return speedKmh;
  }

  static int? _first(List<int> values) => values.isEmpty ? null : values.first;

  /// Up to 4 bytes, big-endian.
  static int? _bigEndian(List<int> values) {
    if (values.isEmpty) return null;
    var result = 0;
    for (final byte in values.take(4)) {
      result = (result << 8) | (byte & 0xFF);
    }
    return result;
  }

  static int? _tenths(int? value) =>
      value == null ? null : (value / 10).round();
  final Gear gear;

  /// Raw `ID_CAR_POWER_MODE`; only 4 (on) is confirmed. See [isPowerOn].
  final int? powerMode;
  final bool? handbrakeApplied;

  /// Combustion engine running (`READONLY_INFO / 74`, unverified on a car).
  final bool? engineRunning;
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

  // Driver assist (CAR_SETTING). These are the SETTINGS of each function, not live ADAS
  // data: whether it is enabled, not what the cameras see.

  /// At least one assist function reads "on". A car without the ADAS package reads every
  /// switch as 0, which is also what "off" reads, so `false` can mean either.
  final bool adasDetected;
  final bool? aebOn;
  final FcwLevel? fcwLevel;
  final bool? laneDepartureWarningOn;
  final bool? emergencyLaneKeepingOn;
  final bool? laneDeparturePreventionOn;
  final bool? autoHoldOn;

  /// Any lane function (warning, prevention or emergency keeping) is on.
  bool get anyLaneAssistOn =>
      laneDepartureWarningOn == true ||
      laneDeparturePreventionOn == true ||
      emergencyLaneKeepingOn == true;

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

  static int? _percent(Object? value) {
    final v = _int(value);
    return v == null || v < 0 || v > 100 ? null : v;
  }

  static List<int> _ints(Object? value) => value is List
      ? [
          for (final v in value)
            if (v is num) v.toInt(),
        ]
      : const [];

  static double? _double(Object? value) =>
      value is num ? value.toDouble() : null;

  static bool? _bool(Object? value) => value is bool ? value : null;

  @override
  String toString() =>
      'CarTelemetry(${mode.name}, speed: $speedKmh, gear: ${gear.label}, '
      'soc: $batterySoc, range: $totalRangeKm, cabin: $cabinTempLabel, outside: $outsideTempC)';
}
