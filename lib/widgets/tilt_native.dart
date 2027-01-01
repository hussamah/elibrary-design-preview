import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

class TiltSource {
  StreamSubscription<AccelerometerEvent>? _subscription;

  void watch(void Function()? changed) {}

  bool get needsPermission => false;

  void start(void Function(double x, double y) onData) {
    stop();
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      _subscription =
          accelerometerEventStream(
            samplingPeriod: const Duration(milliseconds: 33),
          ).listen(
            (e) {
              final magnitude = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
              if (magnitude < 1) return;
              final x =
                  math.atan2(-e.x, math.sqrt(e.y * e.y + e.z * e.z)) *
                  180 /
                  math.pi;
              final y = math.atan2(e.y, e.z) * 180 / math.pi;
              onData(x, y);
            },
            onError: (Object _) {},
            cancelOnError: false,
          );
    } catch (_) {
      // Devices without motion sensors can still use pointer parallax.
    }
  }

  void stop() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void requestPermission(void Function(bool granted) done) => done(true);
}
