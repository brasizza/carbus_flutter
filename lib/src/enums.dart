/// How [Carbus] talks to the car.
enum CarbusMode {
  /// Head unit when its CAR_INFO service answers; mock on an emulator or when
  /// the service does not connect within the timeout.
  auto,

  /// In-memory parked car. Works on any emulator or phone.
  mock,

  /// Always the real head unit, even if it has not connected yet.
  headUnit,
}

/// Gearbox position (`READONLY_INFO / 26`). P and D are confirmed on the car;
/// R and N are inferred from the P-R-N-D order.
enum Gear {
  p(1, 'P'),
  r(2, 'R'),
  n(3, 'N'),
  d(4, 'D'),
  unknown(null, '–');

  const Gear(this.code, this.label);

  /// The bus value, or null for [unknown].
  final int? code;

  /// Display letter.
  final String label;

  /// Whether the car stands still in this gear. [unknown] counts as moving.
  bool get isStationary => this == p || this == n;

  static Gear fromCode(int? code) => Gear.values.firstWhere(
    (gear) => gear.code != null && gear.code == code,
    orElse: () => Gear.unknown,
  );
}

/// Drive mode (`NEW_ENERGY / 4`). Eco is confirmed on the car.
enum DriveMode {
  eco(0, 'Eco'),
  normal(1, 'Normal'),
  sport(2, 'Sport'),
  unknown(null, '–');

  const DriveMode(this.code, this.label);

  final int? code;
  final String label;

  static DriveMode fromCode(int? code) => DriveMode.values.firstWhere(
    (mode) => mode.code != null && mode.code == code,
    orElse: () => DriveMode.unknown,
  );
}

/// Regeneration level (`NEW_ENERGY / 37`).
enum RegenLevel {
  low(1, 'Baixa'),
  medium(2, 'Média'),
  high(3, 'Alta');

  const RegenLevel(this.command, this.label);

  /// The value the car expects on a write.
  final int command;
  final String label;

  static RegenLevel? fromName(String? name) {
    if (name == null) return null;
    final lower = name.toLowerCase();
    for (final level in RegenLevel.values) {
      if (level.name == lower) return level;
    }
    return null;
  }
}

/// Forward collision warning (`CAR_SETTING / 36`): off, or on with a sensitivity.
enum FcwLevel {
  off('Desligado'),
  near('Próximo'),
  standard('Padrão'),
  far('Distante');

  const FcwLevel(this.label);

  final String label;

  bool get isOn => this != off;

  static FcwLevel? fromName(String? name) {
    if (name == null) return null;
    final lower = name.toLowerCase();
    for (final level in FcwLevel.values) {
      if (level.name == lower) return level;
    }
    return null;
  }
}

/// Where to read the vehicle speed from. EXPERIMENTAL: `READONLY_INFO / 0` is only
/// confirmed at rest, and on a moving Jaecoo 7 the single-value read stayed at 0,
/// which suggests a multi-byte value (a single read returns only the high byte, as
/// with the ranges). Compare the candidates with the car's own speed (a passenger,
/// car moving slowly) and keep the one that matches.
enum SpeedSource {
  auto(
    'Automático',
    'mostrador (119) ou velocidade (0), 2 bytes, o primeiro valor plausível',
  ),
  carSpeed('Item 0 · 1 byte', 'leitura simples (a de antes)'),
  carSpeed16('Item 0 · 2 bytes', 'big-endian, km/h'),
  carSpeed16Tenths('Item 0 · 2 bytes ÷ 10', 'big-endian, décimos de km/h'),
  gauge('Item 119 · 1 byte', 'ID_SPEED_GAUGE_DISPLAY'),
  gauge16('Item 119 · 2 bytes', 'ID_SPEED_GAUGE_DISPLAY big-endian'),
  gauge16Tenths('Item 119 · 2 bytes ÷ 10', 'ID_SPEED_GAUGE_DISPLAY em décimos'),
  display('Energia 9 · 1 byte', 'NEW_ENERGY 9 (também pode ser o modo EV/HEV)');

  const SpeedSource(this.label, this.detail);

  final String label;
  final String detail;

  static SpeedSource fromName(String? name) => SpeedSource.values.firstWhere(
    (s) => s.name == name,
    orElse: () => SpeedSource.auto,
  );
}

/// How to turn the raw engine coolant value (`READONLY_INFO / 100`,
/// `ID_WATER_TEMPERATURE`) into °C. EXPERIMENTAL: the item is undocumented. The head
/// unit passes most CAN signals through unchanged (the outside temperature comes as
/// (°C + 55) × 2), so the likeliest is the usual engine encoding, °C + 40.
///
/// To check: with the engine cold (car parked for hours) the coolant is close to the
/// outside temperature; after ~20 min with the combustion engine running it sits
/// around 85–100 °C.
enum CoolantDecoding {
  offset40('bruto − 40', 'padrão das centrais de motor (o mais provável)'),
  celsius('bruto = °C', 'a central já converteu'),
  scaled075('bruto × 0,75 − 48', 'escala de algumas centrais de motor'),
  half55('bruto ÷ 2 − 55', 'mesma conta da temperatura externa');

  const CoolantDecoding(this.label, this.detail);

  final String label;
  final String detail;

  /// °C, or null when [raw] decodes to something no engine reads (-30..150 °C).
  int? decode(int raw) {
    final celsius = switch (this) {
      CoolantDecoding.offset40 => raw - 40.0,
      CoolantDecoding.celsius => raw.toDouble(),
      CoolantDecoding.scaled075 => raw * 0.75 - 48,
      CoolantDecoding.half55 => raw / 2 - 55,
    };
    return celsius < -30 || celsius > 150 ? null : celsius.round();
  }

  static CoolantDecoding fromName(String? name) =>
      CoolantDecoding.values.firstWhere(
        (d) => d.name == name,
        orElse: () => CoolantDecoding.offset40,
      );
}
