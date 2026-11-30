import 'package:carbus_flutter/carbus_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('carbus_flutter/methods');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
          return {
            'initialized': true,
            'mode': 'mock',
            'connected': true,
            'fellBackToMock': false,
            'emulator': true,
          };
        case 'read':
          return {
            'mode': 'mock',
            'connected': true,
            'timestampMs': 1764522000000,
            'speedKmh': 42,
            'gearCode': 4,
            'powerMode': 4,
            'handbrakeApplied': false,
            'fuelRangeKm': 450,
            'fuelPercent': 45,
            'odometerKm': 12345.0,
            'batterySoc': 80,
            'batteryHealth': 100,
            'electricRangeKm': 85,
            'driveMode': 0,
            'energyFlowMode': 2,
            'regenLevel': 'MEDIUM',
            'cabinTempC': 15,
            'passengerTempC': 22,
            'outsideTempC': 25,
            'fanLevel': 3,
            'climateOn': true,
            'recirculation': null,
          };
        case 'setMockItem':
          return null;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('initialize parses the status', () async {
    final status = await Carbus.initialize(mode: CarbusMode.mock);
    expect(status.isMock, isTrue);
    expect(status.emulator, isTrue);
    expect(status.vendorClientBundled, isTrue);
    expect(calls.first.arguments['mode'], 'mock');
  });

  test('read decodes a telemetry snapshot', () async {
    final t = await Carbus.read();
    expect(t.speedKmh, 42);
    expect(t.gear, Gear.d);
    expect(t.isParked, isFalse);
    expect(t.isPowerOn, isTrue);
    expect(t.driveMode, DriveMode.eco);
    expect(t.regenLevel, RegenLevel.medium);
    expect(t.totalRangeKm, 535);
    expect(t.cabinTempLabel, 'LO');
    expect(t.passengerTempLabel, '22°');
    expect(t.recirculation, isNull);
    expect(t.odometerKm, 12345.0);
  });

  test('CarbusMock.setGear sends the bus code', () async {
    await CarbusMock.setGear(Gear.r);
    final call = calls.lastWhere((c) => c.method == 'setMockItem');
    expect(call.arguments, {
      'module': CarModules.readOnlyInfo,
      'id': ReadOnlyItems.gear,
      'value': 2,
    });
  });

  test('unknown codes decode to unknown', () {
    expect(Gear.fromCode(9), Gear.unknown);
    expect(Gear.fromCode(null), Gear.unknown);
    expect(DriveMode.fromCode(7), DriveMode.unknown);
    expect(RegenLevel.fromName('nope'), isNull);
  });
}
