import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'dart:math' as math;

import '../app_state.dart';
import '../theme.dart';
import 'book_motion.dart';
import 'tilt_native.dart' if (dart.library.js_interop) 'tilt_web.dart';

class BookParallax extends StatefulWidget {
  const BookParallax({super.key, required this.child});
  final Widget child;

  /// Normalized tilt, each component between -1 and 1.
  static ValueListenable<Offset>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ParallaxScope>()?.tilt;

  static ValueListenable<double>? lampOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ParallaxScope>()?.lamp;

  static ValueListenable<Offset>? lightOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ParallaxScope>()?.light;

  static BookMotionDriver? driverOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ParallaxScope>()?.driver;

  static ValueListenable<int>? settleOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ParallaxScope>()?.settle;

  @override
  State<BookParallax> createState() => _BookParallaxState();
}

class _ParallaxScope extends InheritedWidget {
  const _ParallaxScope({
    required this.tilt,
    required this.lamp,
    required this.light,
    required this.settle,
    required this.driver,
    required super.child,
  });
  final ValueListenable<Offset> tilt;
  final ValueListenable<double> lamp;
  final ValueListenable<Offset> light;
  final ValueListenable<int> settle;
  final BookMotionDriver driver;

  @override
  bool updateShouldNotify(_ParallaxScope oldWidget) => tilt != oldWidget.tilt;
}

class _BookParallaxState extends State<BookParallax>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _driver = BookMotionDriver();
  final _tilt = ValueNotifier<Offset>(Offset.zero);
  final _lamp = ValueNotifier<double>(0);
  final _light = ValueNotifier<Offset>(Offset.zero);
  final _settle = ValueNotifier<int>(0);
  double _lampAngle = 0;
  double _lampVelocity = 0;
  double _lampInput1 = 0;
  double _lampInput2 = 0;
  double _lampTime = 0;
  bool _wasTilted = false;
  final _source = TiltSource();
  final _clock = Stopwatch()..start();
  late final Ticker _ticker;
  Duration _previousTick = Duration.zero;

  bool _enabled = false;
  bool _running = false;
  bool _hasSensor = false;
  bool _foreground = true;
  bool _permissionDismissed = false;

  Offset? _baseline;
  Offset _filtered = Offset.zero;
  Offset _target = Offset.zero;
  Offset _lastMovement = Offset.zero;
  Offset _velocity = Offset.zero;
  Duration _lastInput = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _ticker = createTicker(_tick);
    _source.watch(() {
      if (!mounted) return;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      SchedulerBinding.instance.ensureVisualUpdate();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final state = AppScope.of(context);
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    final enabled =
        state.bookTilt &&
        !MediaQuery.disableAnimationsOf(context) &&
        visible &&
        _foreground;
    _enabled = enabled;
    if (enabled && !_running) {
      _running = true;
      _reset();
      _source.start(_sensor);
      _wake();
    } else if (!enabled && _running) {
      _running = false;
      _source.stop();
      _ticker.stop();
      _reset();
    }
  }

  void _reset() {
    _baseline = null;
    _hasSensor = false;
    _filtered = Offset.zero;
    _target = Offset.zero;
    _velocity = Offset.zero;
    _lastMovement = Offset.zero;
    // Avoid notifying descendants while this widget is building.
    _lampAngle = 0;
    _lampVelocity = 0;
    _lampInput1 = 0;
    _lampInput2 = 0;
    _wasTilted = false;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _running) return;
      _driver.reset();
      _tilt.value = Offset.zero;
      _lamp.value = 0;
      _light.value = Offset.zero;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs make the app briefly inactive; keep the pending
    // request, but stop sensors whenever the app is actually hidden or paused.
    _foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (mounted) setState(_sync);
  }

  static double _delta(double a, double b) {
    var d = (a - b) % 360;
    if (d > 180) d -= 360;
    return d;
  }

  static Offset _difference(Offset a, Offset b) =>
      Offset(_delta(a.dx, b.dx), _delta(a.dy, b.dy));

  void _sensor(double x, double y) {
    if (!_running || !x.isFinite || !y.isFinite) return;
    final raw = Offset(x, y);
    if (_baseline == null || !_hasSensor) {
      _hasSensor = true;
      _baseline = raw;
      _filtered = raw;
      _lastMovement = raw;
      _lastInput = _clock.elapsed;
      return;
    }
    final change = _difference(raw, _filtered);
    _filtered += change * .10;
    if (_difference(_filtered, _lastMovement).distance >= 1.1) {
      _lastMovement = _filtered;
      _lastInput = _clock.elapsed;
      final d = _difference(_filtered, _baseline!);
      _target = Offset(
        (d.dx / 22).clamp(-1.0, 1.0).toDouble(),
        (d.dy / 22).clamp(-1.0, 1.0).toDouble(),
      );
      _wake();
    } else if (_clock.elapsed - _lastInput <
        const Duration(milliseconds: 1200)) {
      _wake();
    }
  }

  void _wake() {
    if (_running && !_ticker.isActive) {
      _previousTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = _previousTick == Duration.zero
        ? 1 / 60
        : ((elapsed - _previousTick).inMicroseconds / 1000000)
              .clamp(0.0, .05)
              .toDouble();
    _previousTick = elapsed;
    final still =
        _clock.elapsed - _lastInput > const Duration(milliseconds: 1200);
    if (still) {
      _target = Offset.zero;
      if (_hasSensor) _baseline = _filtered;
    }
    final current = _tilt.value;
    // Critically damped motion settles smoothly in roughly 700-800 ms.
    const omega = 8.0;
    final displacement = current - _target;
    final c = _velocity + displacement * omega;
    final decay = math.exp(-omega * dt);
    var next = _target + (displacement + c * dt) * decay;
    _velocity = (_velocity - c * (omega * dt)) * decay;
    if ((next - _target).distance < .0015 && _velocity.distance < .01) {
      next = _target;
      _velocity = Offset.zero;
    }
    next = Offset(
      next.dx.clamp(-1.0, 1.0).toDouble(),
      next.dy.clamp(-1.0, 1.0).toDouble(),
    );

    if (next.distance > .18) _wasTilted = true;
    if (still && _wasTilted && next.distance < .12) {
      _wasTilted = false;
      _settle.value++;
    }

    // Two slow low-pass stages remove quick phone movements before driving
    // the heavy pendulum.
    _lampInput1 += (_target.dx - _lampInput1) * (1 - math.exp(-dt / .85));
    _lampInput2 += (_lampInput1 - _lampInput2) * (1 - math.exp(-dt / .85));
    _lampTime += dt;

    const maxLamp = 9 * math.pi / 180;
    const pendulum = 2 * math.pi / 3.0;
    const damping = .68;
    final idle = math.sin(_lampTime * 2 * math.pi / 10.0) * .55 * math.pi / 180;
    final equilibrium = _lampInput2 * maxLamp * .75 + idle;
    final acceleration =
        -pendulum * pendulum * math.sin(_lampAngle - equilibrium) -
        2 * damping * pendulum * _lampVelocity;
    _lampVelocity += acceleration * dt;
    _lampAngle += _lampVelocity * dt;
    if (_lampAngle.abs() > maxLamp) {
      _lampAngle = _lampAngle.clamp(-maxLamp, maxLamp).toDouble();
      _lampVelocity = 0;
    }

    _driver.update(_target, dt, still);

    // Idle animation is very slow; repaint it at about 30 frames per second.
    _paintAccumulator += dt;
    final moving = next != current || _velocity.distance > .001 || !still;
    if (moving || _paintAccumulator >= 1 / 30) {
      _paintAccumulator = 0;
      if (_tilt.value != next) _tilt.value = next;
      _lamp.value = _lampAngle;
      final light = Offset(
        (next.dx * .85 + (_lampAngle / maxLamp) * .30)
            .clamp(-1.0, 1.0)
            .toDouble(),
        next.dy,
      );
      if ((_light.value - light).distance > .0008 ||
          (light == Offset.zero && _light.value != light)) {
        _light.value = light;
      }
    }
  }

  double _paintAccumulator = 0;

  void _mouse(PointerHoverEvent event) {
    if (!_running || _hasSensor || event.kind != PointerDeviceKind.mouse) {
      return;
    }
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final x = ((event.localPosition.dx / size.width) * 2 - 1)
        .clamp(-1.0, 1.0)
        .toDouble();
    final y = ((event.localPosition.dy / size.height) * 2 - 1)
        .clamp(-1.0, 1.0)
        .toDouble();
    _target = Offset(x * .45, y * .45);
    _lastInput = _clock.elapsed;
    _wake();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _source.watch(null);
    if (_running) _source.stop();
    _ticker.dispose();
    _tilt.dispose();
    _lamp.dispose();
    _light.dispose();
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final showPermission =
        _enabled && !_permissionDismissed && _source.needsPermission;
    return _ParallaxScope(
      tilt: _tilt,
      lamp: _lamp,
      light: _light,
      settle: _settle,
      driver: _driver,
      child: MouseRegion(
        onHover: _mouse,
        child: Stack(
          children: [
            widget.child,
            if (showPermission)
              Positioned(
                left: 18,
                bottom: 30 + MediaQuery.paddingOf(context).bottom,
                child: Material(
                  color: T.navyCard,
                  elevation: 4,
                  shape: const StadiumBorder(
                    side: BorderSide(color: T.navyLine),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () {
                      _source.requestPermission((granted) {
                        if (!mounted) return;
                        setState(() {
                          if (!granted) _permissionDismissed = true;
                        });
                        if (granted && _running) {
                          _source.stop();
                          _source.start(_sensor);
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.screen_rotation_rounded,
                            size: 16,
                            color: T.textOnNavy,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            state.isAr
                                ? 'اضغط لتفعيل حركة الكتب'
                                : 'Tap to enable book motion',
                            style: const TextStyle(
                              color: T.textOnNavy,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
