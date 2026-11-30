import 'enums.dart';

/// What [Carbus.initialize] ended up with.
class CarbusStatus {
  const CarbusStatus({
    required this.initialized,
    required this.mode,
    required this.connected,
    required this.fellBackToMock,
    required this.emulator,
    this.vendorClientBundled = true,
  });

  factory CarbusStatus.fromMap(Map<Object?, Object?> map) => CarbusStatus(
        initialized: map['initialized'] == true,
        mode: _mode(map['mode']),
        connected: map['connected'] == true,
        fellBackToMock: map['fellBackToMock'] == true,
        emulator: map['emulator'] == true,
        vendorClientBundled: map['vendorClientBundled'] != false,
      );

  static const notInitialized = CarbusStatus(
    initialized: false,
    mode: null,
    connected: false,
    fellBackToMock: false,
    emulator: false,
  );

  final bool initialized;

  /// [CarbusMode.mock] or [CarbusMode.headUnit]; null before initialize.
  final CarbusMode? mode;

  /// Whether the CAR_INFO service answers (always true for the mock).
  final bool connected;

  /// [CarbusMode.auto] was asked, the head unit did not connect in time and the
  /// plugin is serving mock data. Show this to the user: the numbers are fake.
  final bool fellBackToMock;

  /// Running on an Android emulator.
  final bool emulator;

  /// Whether the head unit's client (jconfig-carbus `vdbus-client`) is packaged
  /// in this APK. The car has no copy of it: when false, real reads are
  /// impossible, `auto` falls back to the mock and `headUnit` fails with
  /// `VENDOR_CLIENT_MISSING`.
  final bool vendorClientBundled;

  bool get isMock => mode == CarbusMode.mock;

  static CarbusMode? _mode(Object? value) {
    for (final mode in CarbusMode.values) {
      if (mode.name == value) return mode;
    }
    return null;
  }

  @override
  String toString() => 'CarbusStatus(mode: ${mode?.name}, connected: $connected, '
      'fellBackToMock: $fellBackToMock, emulator: $emulator, '
      'vendorClientBundled: $vendorClientBundled)';
}
