import 'car_telemetry.dart';

/// What moves the car. The head unit has it in its end-of-line configuration, but
/// the plugin cannot decode those bits yet, so apps guess it from the telemetry
/// ([PowertrainGuess]) and let the user correct it.
///
/// It matters because a car without a traction battery still answers the
/// `NEW_ENERGY` items: on a combustion-only Omoda the energy-flow mode reads 1
/// ("charger connected") when parked and the battery SoC reads 255 at start.
enum Powertrain {
  combustion('Combustão', 'só motor a combustão'),
  hybrid('Híbrido', 'híbrido sem tomada (HEV)'),
  plugIn('Plug-in / elétrico', 'tem tomada (PHEV ou elétrico)');

  const Powertrain(this.label, this.detail);

  final String label;
  final String detail;

  /// Battery SoC, electric range, regeneration and the energy-flow modes mean something.
  bool get hasTractionBattery => this != combustion;

  /// Can charge from the grid: "charger connected" and "charging" are real.
  bool get canPlugIn => this == plugIn;

  static Powertrain? fromName(String? name) {
    for (final p in values) {
      if (p.name == name) return p;
    }
    return null;
  }
}

/// Guesses the [Powertrain] from what the car reports during the session.
///
/// Only a plug-in can be told apart for sure: it reports an electric range. A
/// combustion-only car and a hybrid without a plug look the same from here, so
/// anything without an electric range is taken as [Powertrain.combustion]; a
/// hybrid owner picks [Powertrain.hybrid] by hand.
class PowertrainGuess {
  bool _sawElectricRange = false;

  /// The guess so far, after [t].
  Powertrain feed(CarTelemetry t) {
    if ((t.electricRangeKm ?? 0) > 0) _sawElectricRange = true;
    return current;
  }

  Powertrain get current =>
      _sawElectricRange ? Powertrain.plugIn : Powertrain.combustion;

  void reset() => _sawElectricRange = false;
}
