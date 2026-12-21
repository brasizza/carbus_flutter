import 'dart:ui' show Size;

import 'package:flutter/services.dart';

import 'carbus.dart';

/// A display Android knows about (the centre screen, the cluster, an emulator
/// secondary display...).
class CarDisplay {
  const CarDisplay({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.densityDpi,
    required this.isDefault,
    required this.likelyCluster,
  });

  factory CarDisplay.fromMap(Map<Object?, Object?> map) => CarDisplay(
    id: (map['id'] as num?)?.toInt() ?? -1,
    name: map['name'] as String? ?? '',
    width: (map['width'] as num?)?.toInt() ?? 0,
    height: (map['height'] as num?)?.toInt() ?? 0,
    densityDpi: (map['densityDpi'] as num?)?.toInt() ?? 160,
    isDefault: map['isDefault'] == true,
    likelyCluster: map['likelyCluster'] == true,
  );

  final int id;
  final String name;
  final int width;
  final int height;
  final int densityDpi;

  /// The centre screen the app normally runs on.
  final bool isDefault;

  /// Not the default display and named like a cluster ("cluster", "meter"...).
  final bool likelyCluster;

  double get aspectRatio => height == 0 ? 1 : width / height;

  /// Size in logical pixels (dp), what a Flutter layout sees on that display.
  Size get logicalSize =>
      Size(width * 160 / densityDpi, height * 160 / densityDpi);

  @override
  String toString() =>
      'CarDisplay($id "$name" ${width}x$height @${densityDpi}dpi)';
}

class ClusterShowResult {
  const ClusterShowResult({
    required this.displayId,
    required this.displayName,
    required this.signalled,
  });

  final int displayId;
  final String displayName;

  /// The cluster acknowledged the "navigation area to an app" signal (head unit only).
  /// False on the emulator, or when the `carlan` domain did not connect: the window still
  /// opened, but the cluster may keep drawing its own content over it.
  final bool signalled;
}

/// Puts a screen of your app on the instrument cluster.
///
/// It uses jconfig-carbus's `ClusterNavigation` to ask the cluster for its
/// navigation area, then starts [show]'s `activity` on the cluster display.
/// That activity is a `FlutterActivity` subclass in your app whose Dart
/// entrypoint draws the cluster screen:
///
/// ```kotlin
/// class ClusterActivity : FlutterActivity() {
///     override fun getDartEntrypointFunctionName() = "clusterMain"
/// }
/// ```
///
/// ```dart
/// @pragma('vm:entry-point')
/// void clusterMain(List<String> args) => runApp(MyClusterScreen(args));
/// ```
///
/// On the emulator there is no cluster: add a secondary display in the
/// emulator's Extended controls > Displays and [show] uses it.
///
/// This sends signals to the car's cluster (display only, nothing that drives).
abstract final class CarbusCluster {
  static MethodChannel get _methods => Carbus.channel;

  /// Every display, the default one included.
  static Future<List<CarDisplay>> displays() async {
    final list =
        await _methods.invokeListMethod<Object?>('clusterDisplays') ?? const [];
    return [
      for (final item in list)
        CarDisplay.fromMap(item as Map<Object?, Object?>),
    ];
  }

  /// Starts [activity] (fully qualified class name) on the cluster.
  ///
  /// [displayId] picks the display; by default the first non-default display
  /// named like a cluster, else the first non-default display. [args] reach the
  /// Dart entrypoint. Anything already on the cluster is closed first, so
  /// calling [show] again (say, with another theme) replaces it.
  ///
  /// Errors: `NO_CLUSTER_DISPLAY`, `LAUNCH_DENIED` (the display does not accept
  /// the app's windows), `ACTIVITY_NOT_FOUND`.
  static Future<ClusterShowResult> show({
    required String activity,
    int? displayId,
    List<String> args = const [],
  }) async {
    await Carbus.ensureInitialized();
    final map = await _methods.invokeMapMethod<Object?, Object?>(
      'clusterShow',
      {'activity': activity, 'displayId': ?displayId, 'args': args},
    );
    return ClusterShowResult(
      displayId: (map?['displayId'] as num?)?.toInt() ?? -1,
      displayName: map?['displayName'] as String? ?? '',
      signalled: map?['signalled'] == true,
    );
  }

  /// Closes the cluster screen and gives the navigation area back to the car.
  /// Returns whether a cluster screen was open.
  ///
  /// Pass [resetHandshake] when the car turns off (or the head unit wakes from
  /// sleep): the cluster restarts with the car and forgets that an app asked for
  /// its navigation area, so the next [show] must open the handshake again
  /// instead of only moving the area.
  static Future<bool> hide({bool resetHandshake = false}) async {
    final map = await _methods.invokeMapMethod<Object?, Object?>(
      'clusterHide',
      {'resetHandshake': resetHandshake},
    );
    return map?['closed'] == true;
  }
}
