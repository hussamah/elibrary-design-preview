import 'dart:ui' show Offset;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

class BookPhysics {
  BookPhysics(String id, {double slenderness = 1.52, double thickness = .21}) {
    var seed = 2166136261;
    for (final unit in id.codeUnits) {
      seed = ((seed ^ unit) * 16777619) & 0x7fffffff;
    }
    final random = math.Random(seed);
    final shape = ((slenderness - 1.5) * .35 + (.21 - thickness) * 1.1)
        .clamp(-.10, .10)
        .toDouble();
    mass = (.82 + random.nextDouble() * .36 - shape).clamp(.75, 1.3);
    final omega = 6.6 + random.nextDouble() * 2.7;
    stiffness = mass * omega * omega;
    dampingRatio = .78 + random.nextDouble() * .22;
    damping = 2 * dampingRatio * math.sqrt(stiffness * mass);
    amplitude = ((.70 + random.nextDouble() * .60) + shape)
        .clamp(.70, 1.30)
        .toDouble();
    delay = random.nextDouble() * .11;
    rockingPeriod = .70 + random.nextDouble() * .20;
    rockingDamping = .90 + random.nextDouble() * .55;
    rockingAmplitude = .70 + random.nextDouble() * .30;
    direction = random.nextBool() ? 1 : -1;
  }

  late final double mass;
  late final double stiffness;
  late final double dampingRatio;
  late final double damping;
  late final double amplitude;
  late final double delay;
  late final double rockingPeriod;
  late final double rockingDamping;
  late final double rockingAmplitude;
  late final double direction;
}

class IndividualBookMotion {
  IndividualBookMotion({
    required this.id,
    required this.physics,
    required this.delay,
    required this.onSettled,
  });

  final String id;
  BookPhysics physics;
  double delay;
  final void Function(double direction) onSettled;
  final value = ValueNotifier<Offset>(Offset.zero);
  Offset velocity = Offset.zero;
  bool _wasTilted = false;

  void update(BookMotionDriver driver, double dt) {
    final target = driver.sample(driver.now - delay) * physics.amplitude;
    final p = physics;
    // Semi-implicit integration; split longer frames for stability.
    final steps = math.max(1, (dt / .016).ceil());
    final h = dt / steps;
    var position = value.value;
    for (var i = 0; i < steps; i++) {
      final acceleration =
          ((target - position) * p.stiffness - velocity * p.damping) / p.mass;
      velocity += acceleration * h;
      position += velocity * h;
    }
    position = Offset(
      position.dx.clamp(-1.30, 1.30).toDouble(),
      position.dy.clamp(-1.30, 1.30).toDouble(),
    );
    if (position.distance > .15) _wasTilted = true;
    if (_wasTilted &&
        driver.returning &&
        target.distance < .01 &&
        position.distance < .16) {
      _wasTilted = false;
      onSettled(position.dx.abs() > .005 ? -position.dx.sign : p.direction);
    }
    if ((position - value.value).distance > .00025 ||
        (target == Offset.zero &&
            position.distance < .001 &&
            value.value != Offset.zero)) {
      value.value =
          target == Offset.zero &&
              position.distance < .001 &&
              velocity.distance < .005
          ? Offset.zero
          : position;
    }
  }

  void reset() {
    velocity = Offset.zero;
    _wasTilted = false;
    value.value = Offset.zero;
  }

  void dispose() => value.dispose();
}

class BookMotionDriver {
  final Stopwatch _clock = Stopwatch()..start();
  final Set<IndividualBookMotion> _books = {};
  final List<(double, Offset)> _history = [(0, Offset.zero)];
  bool returning = false;

  double get now => _clock.elapsedMicroseconds / 1000000;

  void add(IndividualBookMotion book) => _books.add(book);
  void remove(IndividualBookMotion book) => _books.remove(book);

  Offset sample(double time) {
    for (var i = _history.length - 1; i >= 0; i--) {
      final entry = _history[i];
      if (entry.$1 <= time) {
        if (i == _history.length - 1) return entry.$2;
        final next = _history[i + 1];
        final span = next.$1 - entry.$1;
        if (span <= 0) return next.$2;
        return Offset.lerp(entry.$2, next.$2, (time - entry.$1) / span)!;
      }
    }
    return _history.first.$2;
  }

  void update(Offset target, double dt, bool isReturning) {
    returning = isReturning;
    final time = now;
    _history.add((time, target));
    while (_history.length > 2 && _history[1].$1 < time - .35) {
      _history.removeAt(0);
    }
    for (final book in _books) {
      book.update(this, dt);
    }
  }

  void reset() {
    _history
      ..clear()
      ..add((now, Offset.zero));
    returning = false;
    for (final book in _books) {
      book.reset();
    }
  }
}
