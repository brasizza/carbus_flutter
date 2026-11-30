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
