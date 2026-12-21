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
                'adasDetected': true,
                'aebOn': true,
                'fcwLevel': 'STANDARD',
                'laneDepartureWarningOn': false,
                'emergencyLaneKeepingOn': true,
                'laneDeparturePreventionOn': null,
                'autoHoldOn': false,
              };
            case 'clusterDisplays':
              return [
                {
                  'id': 0,
                  'name': 'Built-in',
                  'width': 1440,
                  'height': 1920,
                  'densityDpi': 240,
                  'isDefault': true,
                  'likelyCluster': false,
                },
                {
                  'id': 2,
                  'name': 'Cluster',
                  'width': 1920,
                  'height': 720,
                  'densityDpi': 160,
                  'isDefault': false,
                  'likelyCluster': true,
                },
              ];
            case 'setMockItem':
              return null;
            case 'clusterHide':
              return {'closed': true, 'signalled': true};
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
    // flutter test runs in debug mode: fallback allowed by default
    expect(calls.first.arguments['allowMockFallback'], isTrue);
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
    expect(t.adasDetected, isTrue);
    expect(t.fcwLevel, FcwLevel.standard);
    expect(t.anyLaneAssistOn, isTrue);
    expect(t.laneDeparturePreventionOn, isNull);
  });

  test('cluster displays are parsed', () async {
    final displays = await CarbusCluster.displays();
    expect(displays, hasLength(2));
    final cluster = displays.firstWhere((d) => d.likelyCluster);
    expect(cluster.id, 2);
    expect(cluster.logicalSize.width, 1920);
    expect(cluster.aspectRatio, closeTo(2.67, 0.01));
  });

  test('cluster hide keeps the handshake unless asked to reset it', () async {
    expect(await CarbusCluster.hide(), isTrue);
    expect(calls.last.arguments, {'resetHandshake': false});
    await CarbusCluster.hide(resetHandshake: true);
    expect(calls.last.arguments, {'resetHandshake': true});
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

  group('speed decoding', () {
    CarTelemetry car({
      List<int> raw = const [],
      List<int> gauge = const [],
      int? single,
    }) => CarTelemetry(
      timestamp: DateTime(2026),
      mode: CarbusMode.headUnit,
      connected: true,
      speedKmh: single,
      speedRaw: raw,
      speedGaugeRaw: gauge,
    );

    test('two bytes big-endian', () {
      final t = car(raw: [0, 62], single: 0);
      expect(t.speedFrom(SpeedSource.carSpeed), 0);
      expect(t.speedFrom(SpeedSource.carSpeed16), 62);
      expect(
        car(raw: [0x02, 0x58]).speedFrom(SpeedSource.carSpeed16Tenths),
        60,
      );
    });

    test(
      'auto prefers the gauge, skips implausible values, falls back to the single read',
      () {
        expect(
          car(gauge: [0, 80], raw: [0, 79]).speedFrom(SpeedSource.auto),
          80,
        );
        expect(
          car(gauge: [0x02, 0x58], raw: [0, 60]).speedFrom(SpeedSource.auto),
          60,
        );
        expect(car(single: 12).speedFrom(SpeedSource.auto), 12);
      },
    );
  });

  group('coolant temperature', () {
    CarTelemetry car(List<int> raw) => CarTelemetry(
      timestamp: DateTime(2026),
      mode: CarbusMode.headUnit,
      connected: true,
      coolantTempRaw: raw,
    );

    test('decodings', () {
      expect(car([130]).coolantTempC(), 90);
      expect(car([0, 130]).coolantTempC(CoolantDecoding.offset40), 90);
      expect(car([90]).coolantTempC(CoolantDecoding.celsius), 90);
      expect(car([184]).coolantTempC(CoolantDecoding.scaled075), 90);
      expect(
        car([0x01, 0x22]).coolantTempC(CoolantDecoding.half55),
        90,
      ); // 290 needs 2 bytes
    });

    test('no value', () {
      expect(car([]).coolantTempC(), isNull);
      expect(car([0xFF]).coolantTempC(), isNull);
      expect(car([0]).coolantTempC(), isNull); // -40 °C: not a reading
    });
  });

  group('powertrain', () {
    CarTelemetry car({int? evRange, int? soc}) => CarTelemetry.fromMap({
      'mode': 'headUnit',
      'connected': true,
      'timestampMs': 0,
      'electricRangeKm': evRange,
      'batterySoc': soc,
    });

    test('an electric range means plug-in, and it sticks', () {
      final guess = PowertrainGuess();
      expect(guess.feed(car(evRange: 0)), Powertrain.combustion);
      expect(guess.feed(car(evRange: 42)), Powertrain.plugIn);
      expect(guess.feed(car(evRange: 0)), Powertrain.plugIn);
      guess.reset();
      expect(guess.current, Powertrain.combustion);
    });

    test('a SoC outside 0..100 is no value', () {
      expect(car(soc: 255).batterySoc, isNull);
      expect(car(soc: 62).batterySoc, 62);
    });
  });

  test('unknown codes decode to unknown', () {
    expect(Gear.fromCode(9), Gear.unknown);
    expect(Gear.fromCode(null), Gear.unknown);
    expect(DriveMode.fromCode(7), DriveMode.unknown);
    expect(RegenLevel.fromName('nope'), isNull);
  });
}
