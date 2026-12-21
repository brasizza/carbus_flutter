import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'car_telemetry.dart';
import 'carbus_status.dart';
import 'enums.dart';

/// Entry point of the plugin.
///
/// ```dart
/// await Carbus.initialize();               // auto: head unit or mock
/// Carbus.telemetry().listen((t) => print(t.speedKmh));
/// ```
///
/// Version 0.1 only reads from the car. Writes exist only for the mock
/// ([setMockItem], [CarbusMock]) so an emulator can simulate driving.
abstract final class Carbus {
  static const MethodChannel _methods = MethodChannel('carbus_flutter/methods');
  static const EventChannel _events = EventChannel('carbus_flutter/telemetry');

  static CarbusStatus _status = CarbusStatus.notInitialized;
  static Future<CarbusStatus>? _initializing;

  /// Only Android is supported: the head unit runs Android.
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// The status from the last [initialize].
  static CarbusStatus get currentStatus => _status;

  /// Connects to the car (or the mock).
  ///
  /// With [CarbusMode.auto] the plugin uses the mock on an emulator; on a real
  /// device it waits up to [connectTimeout] for the head unit's CAR_INFO
  /// service and falls back to the mock when it does not answer
  /// ([CarbusStatus.fellBackToMock]).
  ///
  /// Calling it again with [CarbusMode.auto] or the same mode returns the
  /// current status; a different explicit mode switches.
  /// [debugLogging] sends jconfig-carbus logs to logcat.
  ///
  /// [allowMockFallback] decides what `auto` does on a real device when the
  /// head unit does not answer: true serves the mock (handy while developing),
  /// false keeps the real proxy and reports `connected: false`, so a car never
  /// shows simulated numbers. Defaults to true in debug/profile builds and
  /// **false in release builds**. The emulator always gets the mock.
  static Future<CarbusStatus> initialize({
    CarbusMode mode = CarbusMode.auto,
    Duration connectTimeout = const Duration(seconds: 3),
    bool debugLogging = false,
    bool? allowMockFallback,
  }) {
    final pending = _initializing;
    if (pending != null) return pending;
    final future = _initialize(
      mode,
      connectTimeout,
      debugLogging,
      allowMockFallback ?? !kReleaseMode,
    );
    _initializing = future;
    return future.whenComplete(() => _initializing = null);
  }

  static Future<CarbusStatus> _initialize(
    CarbusMode mode,
    Duration connectTimeout,
    bool debugLogging,
    bool allowMockFallback,
  ) async {
    _ensureSupported();
    final map = await _methods.invokeMapMethod<Object?, Object?>('initialize', {
      'mode': mode.name,
      'connectTimeoutMs': connectTimeout.inMilliseconds,
      'debugLogging': debugLogging,
      'allowMockFallback': allowMockFallback,
    });
    return _status = CarbusStatus.fromMap(map ?? const {});
  }

  /// Fresh status from the platform (connected may change over time).
  static Future<CarbusStatus> status() async {
    _ensureSupported();
    final map = await _methods.invokeMapMethod<Object?, Object?>('status');
    return _status = CarbusStatus.fromMap(map ?? const {});
  }

  /// One telemetry snapshot.
  static Future<CarTelemetry> read() async {
    await _ensureInitialized();
    final map = await _methods.invokeMapMethod<Object?, Object?>('read');
    return CarTelemetry.fromMap(map ?? const {});
  }

  /// Telemetry polled every [interval] (minimum 100 ms).
  ///
  /// The head unit has no push for these items, so the plugin polls on a
  /// background thread. Only one interval is active at a time: listening again
  /// with another interval restarts the polling.
  static Stream<CarTelemetry> telemetry({
    Duration interval = const Duration(milliseconds: 500),
  }) async* {
    await _ensureInitialized();
    yield* _events
        .receiveBroadcastStream({'intervalMs': interval.inMilliseconds})
        .map((event) => CarTelemetry.fromMap(event as Map<Object?, Object?>));
  }

  /// Raw CAR_INFO read of one item; null when the read fails.
  /// Use [CarModules] and the item classes, or ids from jconfig-carbus docs.
  static Future<int?> readItem(int module, int id) async {
    await _ensureInitialized();
    return _methods.invokeMethod<int>('readItem', {'module': module, 'id': id});
  }

  /// Raw read of an item that answers with a byte array (ranges, counters).
  static Future<List<int>> readItems(int module, int id) async {
    await _ensureInitialized();
    final values = await _methods.invokeListMethod<int>('readItems', {
      'module': module,
      'id': id,
    });
    return values ?? const [];
  }

  /// Mock only: sets an item of the simulated car. Throws a
  /// [PlatformException] with code `NOT_MOCK` on the real head unit.
  static Future<void> setMockItem(int module, int id, int value) async {
    await _ensureInitialized();
    await _methods.invokeMethod<void>('setMockItem', {
      'module': module,
      'id': id,
      'value': value,
    });
  }

  /// Mock only: sets an array item (ranges, counters).
  static Future<void> setMockItems(int module, int id, List<int> values) async {
    await _ensureInitialized();
    await _methods.invokeMethod<void>('setMockItems', {
      'module': module,
      'id': id,
      'values': values,
    });
  }

  /// Mock only: a car with ([present]) or without the ADAS package.
  static Future<void> setMockAdas(bool present) async {
    await _ensureInitialized();
    await _methods.invokeMethod<void>('setMockAdas', {'present': present});
  }

  /// Mock only: back to the seeded parked car.
  static Future<void> resetMock() async {
    await _ensureInitialized();
    await _methods.invokeMethod<void>('resetMock');
  }

  /// Internal: lets [CarbusCluster] share the channel and the lazy initialize.
  static MethodChannel get channel => _methods;

  /// Internal: initializes with defaults when nobody did yet.
  static Future<void> ensureInitialized() => _ensureInitialized();

  static Future<void> _ensureInitialized() async {
    if (!_status.initialized) await initialize();
  }

  static void _ensureSupported() {
    if (!isSupported) {
      throw UnsupportedError('carbus_flutter only runs on Android.');
    }
  }
}
