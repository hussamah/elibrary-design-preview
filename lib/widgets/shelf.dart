import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app_state.dart';
import '../theme.dart';
import 'book_cover.dart';
import 'book_parallax.dart';
import 'book_motion.dart';

/// One wooden shelf row with 3D books standing on it.
class ShelfRow extends StatelessWidget {
  const ShelfRow({
    super.key,
    required this.books,
    required this.bookWidth,
    required this.bookHeight,
    required this.onTap,
    required this.onLongPress,
    this.seed = 0,
    this.topReduction = 0,
  });

  final double topReduction;
  final List<Book> books;
  final double bookWidth;
  final double bookHeight;
  final void Function(Book) onTap;
  final void Function(Book) onLongPress;
  final int seed;

  static const plankHeight = 22.0;
  static const lipHeight = 12.0;
  static const shadowHeight = 10.0;

  // Distance from the back edge of the plank to the front bottom edge of a book.
  static const bookDepthOnPlank = 15.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height:
          bookHeight +
          28 -
          topReduction +
          plankHeight +
          lipHeight +
          shadowHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: _TiltBuilder(
                transform: _wallTransform,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0x00000000),
                        Color(0x0CFFFFFF),
                        Color(0x10000000),
                        Color(0x08FFFFFF),
                        Color(0x00000000),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 26,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    Colors.black.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          // Paint the plank first so books and their contact shadows sit on it.
          const Positioned(left: 0, right: 0, bottom: 0, child: WoodPlank()),
          Positioned(
            left: 0,
            right: 0,
            bottom: lipHeight + shadowHeight + plankHeight - bookDepthOnPlank,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final rnd = math.Random(seed * 31 + 7);
                    // Keep the same book size on a partially filled last shelf.
                    final slot = math.max(
                      1.0,
                      math.min(
                        bookWidth + 10,
                        constraints.maxWidth / math.max(1, books.length),
                      ),
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final b in books)
                          _StandingBook(
                            key: ValueKey(b.id),
                            book: b,
                            slotWidth: slot,
                            width:
                                (slot - 7) * (0.90 + rnd.nextDouble() * 0.10),
                            height:
                                bookHeight * (0.90 + rnd.nextDouble() * 0.10),
                            lean: (rnd.nextDouble() - 0.5) * 0.055,
                            angle: 0.43 + rnd.nextDouble() * 0.10,
                            thickness: 0.27 + rnd.nextDouble() * 0.09,
                            onTap: () => onTap(b),
                            onLongPress: () => onLongPress(b),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BookOrigin {
  const BookOrigin(this.rect, this.sideRatio, this.depthRatio);
  final Rect rect;
  final double sideRatio;
  final double depthRatio;
}

class BookShelfAnchors {
  static final Map<String, _StandingBookState> _books = {};
  static final ValueNotifier<String?> hidden = ValueNotifier<String?>(null);

  static BookOrigin? origin(String id) {
    final state = _books[id];
    if (state == null || !state.mounted) return null;
    final object = state.context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize)
      return null;
    return BookOrigin(
      state._visualRect.shift(object.localToGlobal(Offset.zero)),
      state._sideRatio,
      state._depthRatio,
    );
  }

  static void setHidden(String id, bool value) {
    if (value) {
      hidden.value = id;
    } else if (hidden.value == id) {
      hidden.value = null;
    }
  }

  static Rect? _globalRect(_StandingBookState state) {
    if (!state.mounted) return null;
    final object = state.context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return null;
    }
    return state._visualRect.shift(object.localToGlobal(Offset.zero));
  }

  static void land(String id) {
    final landed = _books[id];
    if (landed == null || !landed.mounted) return;
    if (MediaQuery.disableAnimationsOf(landed.context)) return;
    final rect = _globalRect(landed);
    _RockClock.instance.kick(id, 2.7);
    if (rect == null) return;

    _StandingBookState? left;
    _StandingBookState? right;
    double leftDistance = double.infinity;
    double rightDistance = double.infinity;
    for (final other in _books.values) {
      if (identical(other, landed)) continue;
      final r = _globalRect(other);
      if (r == null || (r.bottom - rect.bottom).abs() > 12) continue;
      final dx = r.center.dx - rect.center.dx;
      if (dx < 0 && -dx < leftDistance) {
        leftDistance = -dx;
        left = other;
      } else if (dx > 0 && dx < rightDistance) {
        rightDistance = dx;
        right = other;
      }
    }
    final reach = rect.width * 2.2;
    if (left != null && leftDistance <= reach) {
      _RockClock.instance.kick(
        left.widget.book.id,
        -.95,
        delay: .05 + (left._physics.delay * .8),
        vary: false,
      );
    }
    if (right != null && rightDistance <= reach) {
      _RockClock.instance.kick(
        right.widget.book.id,
        .95,
        delay: .05 + (right._physics.delay * .8),
        vary: false,
      );
    }
  }

  static void settleAll() {
    for (final entry in _books.entries) {
      final state = entry.value;
      if (!state.mounted) continue;
      final r = _globalRect(state);
      if (r == null) continue;
      final screen = MediaQuery.sizeOf(state.context);
      if (r.bottom < 0 || r.top > screen.height) continue;
      final direction = state.widget.book.id.hashCode.isEven ? 1.0 : -1.0;
      _RockClock.instance.kick(entry.key, 1.8 * direction);
    }
  }
}

class _RockImpulse {
  _RockImpulse(this.start, this.degrees, this.period, this.damping);
  final double start;
  final double degrees;
  final double period;
  final double damping;
  double get duration => period * 2.65;
}

/// One clock drives the short settling motions of all affected books.
class _RockClock extends ChangeNotifier {
  static final instance = _RockClock();
  final Stopwatch _watch = Stopwatch()..start();
  final Map<String, _RockImpulse> _impulses = {};
  late final Ticker _ticker = Ticker(_tick);

  double get _now => _watch.elapsedMicroseconds / 1000000;

  void kick(String id, double degrees, {double delay = 0, bool vary = true}) {
    final physics = BookShelfAnchors._books[id]?._physics;
    final period = physics?.rockingPeriod ?? .8;
    final damping = physics?.rockingDamping ?? 1.18;
    final amplitude = vary && physics != null
        ? degrees * (.70 + (physics.rockingAmplitude - .70) * 2)
        : degrees;
    // Normalize the first peak; absolute rocking never exceeds three degrees.
    final peak = math.exp(-damping * period / 4);
    _impulses[id] = _RockImpulse(
      _now + delay,
      amplitude.clamp(-3.0, 3.0).toDouble() / peak,
      period,
      damping,
    );
    if (!_ticker.isActive) _ticker.start();
  }

  double angle(String id) {
    final impulse = _impulses[id];
    if (impulse == null) return 0;
    final t = _now - impulse.start;
    if (t <= 0 || t >= impulse.duration) return 0;
    final fadeStart = impulse.duration - .4;
    final endFade = t > fadeStart
        ? ((impulse.duration - t) / .4).clamp(0.0, 1.0)
        : 1.0;
    final degrees =
        impulse.degrees *
        math.sin(2 * math.pi * t / impulse.period) *
        math.exp(-impulse.damping * t) *
        endFade;
    return degrees.clamp(-3.0, 3.0).toDouble() * math.pi / 180;
  }

  void _tick(Duration elapsed) {
    final now = _now;
    _impulses.removeWhere(
      (_, impulse) => now - impulse.start >= impulse.duration,
    );
    notifyListeners();
    if (_impulses.isEmpty) _ticker.stop();
  }

  void stop() {
    if (_ticker.isActive) _ticker.stop();
    _impulses.clear();
    notifyListeners();
  }
}

class _StandingBook extends StatefulWidget {
  const _StandingBook({
    super.key,
    required this.book,
    required this.slotWidth,
    required this.width,
    required this.height,
    required this.lean,
    required this.angle,
    required this.thickness,
    required this.onTap,
    required this.onLongPress,
  });
  final Book book;
  final double slotWidth;
  final double width;
  final double height;
  final double lean;
  final double angle;
  final double thickness;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_StandingBook> createState() => _StandingBookState();
}

class _StandingBookState extends State<_StandingBook> {
  Matrix4 _bookTransform(Offset tilt) {
    if (tilt == Offset.zero) return Matrix4.identity();
    const maxAngle = (5 / 1.3) * math.pi / 180;
    final pivotX = _visualRect.center.dx;
    final pivotY = _visualRect.bottom;
    return Matrix4.identity()
      ..translateByDouble(pivotX + tilt.dx * 3, pivotY, 0, 1)
      ..multiply(Matrix4.identity()..setEntry(3, 2, .0012))
      ..rotateY(tilt.dx * maxAngle)
      ..rotateX(-tilt.dy * maxAngle)
      ..translateByDouble(-pivotX, -pivotY, 0, 1);
  }

  Matrix4 _rockTransform(Offset unused) {
    final angle = _RockClock.instance.angle(widget.book.id);
    if (angle == 0) return Matrix4.identity();
    final x = _visualRect.center.dx;
    final y = _visualRect.bottom;
    return Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..rotateZ(angle)
      ..translateByDouble(-x, -y, 0, 1);
  }

  Matrix4 _shadowTransform(Offset tilt) =>
      Matrix4.translationValues(-tilt.dx * 4, -tilt.dy * 1.5, 0);

  late BookPhysics _physics = _makePhysics();
  BookMotionDriver? _driver;
  IndividualBookMotion? _motion;
  final _individualLight = ValueNotifier<Offset>(Offset.zero);
  ValueListenable<double>? _lampListenable;

  BookPhysics _makePhysics() => BookPhysics(
    widget.book.id,
    slenderness: widget.height / widget.width,
    thickness: widget.thickness,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final driver = BookParallax.driverOf(context);
    final lamp = BookParallax.lampOf(context);
    _lampListenable?.removeListener(_updateLight);
    _lampListenable = lamp;
    _lampListenable?.addListener(_updateLight);
    if (driver != _driver) {
      if (_motion != null) {
        _driver?.remove(_motion!);
        _motion!.value.removeListener(_updateLight);
        _motion!.dispose();
      }
      _driver = driver;
      _motion = null;
      if (driver != null) {
        _physics = _makePhysics();
        final state = AppScope.of(context);
        // Ripple from the side on which the lamp hangs, with stable jitter.
        final rect = _visualRect;
        final w = MediaQuery.sizeOf(context).width;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _motion == null) return;
          final object = context.findRenderObject();
          if (object is RenderBox && object.attached) {
            final x =
                object.localToGlobal(Offset.zero).dx + _visualRect.center.dx;
            final fromLamp = state.isAr ? x / w : 1 - x / w;
            _motion!.delay = (_physics.delay + .07 * fromLamp.clamp(0.0, 1.0))
                .clamp(0.0, .18)
                .toDouble();
          }
        });
        _motion = IndividualBookMotion(
          id: widget.book.id,
          physics: _physics,
          delay: (_physics.delay + (rect.isEmpty ? .035 : .02)).clamp(0.0, .18),
          onSettled: (direction) {
            if (mounted) {
              _RockClock.instance.kick(widget.book.id, 1.7 * direction);
            }
          },
        );
        _motion!.value.addListener(_updateLight);
        driver.add(_motion!);
      }
    }
  }

  void _updateLight() {
    final motion = _motion?.value.value ?? Offset.zero;
    final lamp = (_lampListenable?.value ?? 0) / (9 * math.pi / 180);
    final next = Offset(
      (motion.dx * .85 + lamp * .30).clamp(-1.0, 1.0).toDouble(),
      motion.dy.clamp(-1.0, 1.0).toDouble(),
    );
    if ((next - _individualLight.value).distance > .0008 ||
        (next == Offset.zero && _individualLight.value != Offset.zero)) {
      _individualLight.value = next;
    }
  }

  bool _hover = false;
  bool _lifted = false;
  Timer? _liftTimer;
  Rect _visualRect = Rect.zero;
  double _sideRatio = .17;
  double _depthRatio = .07;

  @override
  void initState() {
    super.initState();
    BookShelfAnchors._books[widget.book.id] = this;
  }

  @override
  void didUpdateWidget(covariant _StandingBook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.id != widget.book.id) {
      if (identical(BookShelfAnchors._books[oldWidget.book.id], this)) {
        BookShelfAnchors._books.remove(oldWidget.book.id);
      }
      BookShelfAnchors._books[widget.book.id] = this;
    }
  }

  @override
  void dispose() {
    _lampListenable?.removeListener(_updateLight);
    if (_motion != null) {
      _driver?.remove(_motion!);
      _motion!.value.removeListener(_updateLight);
      _motion!.dispose();
    }
    _individualLight.dispose();
    if (identical(BookShelfAnchors._books[widget.book.id], this)) {
      BookShelfAnchors._books.remove(widget.book.id);
    }
    _liftTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final c = b.cover;
    final w = widget.width;
    final h = widget.height;
    final d = w * widget.thickness;
    final boxW = widget.slotWidth;
    final boxH = h + 20;
    final active = _lifted || _hover;

    final front = SizedBox(
      width: w,
      height: h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BookCover(book: b, width: w, height: h, shadows: false),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                  width: 0.7,
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0, 0.28, 0.48, 0.72, 1],
                  colors: [
                    Colors.white.withValues(alpha: 0.20),
                    Colors.white.withValues(alpha: 0.07),
                    Colors.white.withValues(alpha: 0.0),
                    Colors.black.withValues(alpha: 0.04),
                    Colors.black.withValues(alpha: 0.24),
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(child: _BookSheen(source: _individualLight)),
        ],
      ),
    );

    final spine = CustomPaint(size: Size(d, h), painter: _SpinePainter(c));
    final top = CustomPaint(size: Size(w, d), painter: _PageEdgesPainter(c));

    final faces = [spine, top, front];
    final faceSizes = [Size(d, h), Size(w, d), Size(w, h)];

    return Semantics(
      button: true,
      label: b.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: () {
            _liftTimer?.cancel();
            setState(() => _lifted = true);
            _liftTimer = Timer(const Duration(milliseconds: 450), () {
              if (mounted) setState(() => _lifted = false);
            });
            widget.onLongPress();
          },
          child: SizedBox(
            width: boxW,
            height: boxH,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: active ? 1 : 0),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              builder: (context, lift, _) {
                // A level front base rests directly on the plank. The side and
                // top faces recede toward the back of the same wooden surface.
                final shownW = math.min(boxW - 3, w);
                final spineW =
                    shownW * (0.15 + (widget.thickness - 0.27) * 0.3);
                final frontW = shownW - spineW;
                final depthY = (w * 0.085).clamp(5.0, 9.0);
                final left = (boxW - shownW) / 2;
                final bottom = boxH - 5 * lift;
                final frontTop = bottom - (h - depthY);
                final backOffsetX = -spineW;

                final spineMatrix = Matrix4.fromList(<double>[
                  spineW / d,
                  depthY / d,
                  0,
                  0,
                  0,
                  (h - depthY) / h,
                  0,
                  0,
                  0,
                  0,
                  1,
                  0,
                  left,
                  frontTop - depthY,
                  0,
                  1,
                ]);
                final topMatrix = Matrix4.fromList(<double>[
                  frontW / w,
                  0,
                  0,
                  0,
                  -backOffsetX / d,
                  depthY / d,
                  0,
                  0,
                  0,
                  0,
                  1,
                  0,
                  left,
                  frontTop - depthY,
                  0,
                  1,
                ]);
                final frontMatrix = Matrix4.fromList(<double>[
                  frontW / w,
                  0,
                  0,
                  0,
                  0,
                  (h - depthY) / h,
                  0,
                  0,
                  0,
                  0,
                  1,
                  0,
                  left + spineW,
                  frontTop,
                  0,
                  1,
                ]);
                final matrices = [spineMatrix, topMatrix, frontMatrix];

                final contact = Path()
                  ..moveTo(left, boxH - depthY)
                  ..lineTo(left + frontW, boxH - depthY)
                  ..lineTo(left + shownW, boxH)
                  ..lineTo(left + spineW, boxH)
                  ..close();

                _visualRect = Rect.fromLTWH(left, frontTop - depthY, shownW, h);
                _sideRatio = spineW / shownW;
                _depthRatio = depthY / h;

                return ValueListenableBuilder<String?>(
                  valueListenable: BookShelfAnchors.hidden,
                  builder: (context, hidden, child) =>
                      Opacity(opacity: hidden == b.id ? 0 : 1, child: child),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Small shadow against the back of the bookcase.
                      Positioned(
                        left: left + 4,
                        top: frontTop + 2,
                        width: shownW,
                        height: h - 3,
                        child: _TiltBuilder(
                          source: _individualLight,
                          transform: _shadowTransform,
                          lighting: true,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.30),
                                    blurRadius: 8 + lift * 6,
                                    spreadRadius: -3,
                                    offset: Offset(4 + lift * 3, 0),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Contact shadow painted on the wooden surface.
                      Positioned.fill(
                        child: _TiltBuilder(
                          source: _individualLight,
                          transform: _shadowTransform,
                          lighting: true,
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _ContactShadowPainter(contact, lift),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: _RockingTransform(
                          transform: _rockTransform,
                          child: _TiltBuilder(
                            source: _motion?.value,
                            transform: _bookTransform,
                            child: RepaintBoundary(
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  for (var i = 0; i < faces.length; i++)
                                    Positioned(
                                      left: 0,
                                      top: 0,
                                      width: faceSizes[i].width,
                                      height: faceSizes[i].height,
                                      child: Transform(
                                        alignment: Alignment.topLeft,
                                        transform: matrices[i],
                                        child: faces[i],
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
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.c);
  final CoverDesign c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final dark = Color.lerp(c.c2, Colors.black, 0.48)!;
    final mid = Color.lerp(c.c1, Colors.black, 0.22)!;
    final light = Color.lerp(c.c1, Colors.white, 0.18)!;
    final path = Path()
      ..moveTo(0, 1.5)
      ..quadraticBezierTo(size.width * 0.5, -0.5, size.width, 0)
      ..lineTo(size.width, size.height)
      ..quadraticBezierTo(
        size.width * 0.4,
        size.height + 0.5,
        0,
        size.height - 1.5,
      )
      ..close();
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: [dark, mid, light, mid, dark],
          stops: const [0, 0.25, 0.62, 0.86, 1],
        ).createShader(r),
    );
    final band = Paint()..color = c.ink.withValues(alpha: 0.48);
    for (final y in [0.09, 0.12, 0.87, 0.90]) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          size.height * y,
          size.width,
          math.max(0.8, size.height * 0.009),
        ),
        band,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SpinePainter oldDelegate) => oldDelegate.c != c;
}

class _PageEdgesPainter extends CustomPainter {
  const _PageEdgesPainter(this.c);
  final CoverDesign c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = Color.lerp(c.c1, Colors.black, 0.25)!);
    final board = (size.height * 0.11).clamp(1.2, 3.0);
    final paper = Rect.fromLTRB(
      size.width * 0.025,
      board,
      size.width - 1.2,
      size.height - board,
    );
    canvas.drawRect(
      paper,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFB9AA8D),
            Color(0xFFF1E7D0),
            Color(0xFFE4D8BE),
            Color(0xFFF8F0DF),
          ],
          stops: [0, 0.18, 0.7, 1],
        ).createShader(paper),
    );
    final line = Paint()
      ..color = const Color(0xFF8F8066).withValues(alpha: 0.55)
      ..strokeWidth = 0.55;
    const count = 9;
    for (var i = 1; i < count; i++) {
      final y = paper.top + paper.height * i / count;
      canvas.drawLine(Offset(paper.left, y), Offset(paper.right, y), line);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - board, size.width, board),
      Paint()..color = Color.lerp(c.c1, Colors.white, 0.22)!,
    );
  }

  @override
  bool shouldRepaint(covariant _PageEdgesPainter oldDelegate) =>
      oldDelegate.c != c;
}

class _ContactShadowPainter extends CustomPainter {
  const _ContactShadowPainter(this.contact, this.lift);
  final Path contact;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      contact.shift(Offset(2 + lift * 2, 1.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55 - lift * 0.2)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3.5 + lift * 2),
    );
    final bounds = contact.getBounds();
    canvas.drawLine(
      Offset(bounds.left + bounds.width * .17, bounds.bottom + .4),
      Offset(bounds.right, bounds.bottom + .4),
      Paint()
        ..color = Colors.black.withValues(alpha: .72 - lift * .4)
        ..strokeWidth = 2.2
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );
  }

  @override
  bool shouldRepaint(covariant _ContactShadowPainter oldDelegate) =>
      oldDelegate.contact != contact || oldDelegate.lift != lift;
}

/// Wooden plank: top surface + front lip with grain.
class WoodPlank extends StatelessWidget {
  const WoodPlank({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: ShelfRow.plankHeight,
          width: double.infinity,
          child: CustomPaint(painter: _WoodPainter(top: true)),
        ),
        SizedBox(
          height: ShelfRow.lipHeight,
          width: double.infinity,
          child: CustomPaint(painter: _WoodPainter(top: false)),
        ),
        Container(
          height: 10,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.55),
                Colors.black.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WoodPainter extends CustomPainter {
  _WoodPainter({required this.top});
  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final colors = top
        ? const [Color(0xFF9A6840), T.woodTop, Color(0xFF5A3620)]
        : const [Color(0xFF6A4126), Color(0xFF4E2E1A), T.woodEdge];
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(rect),
    );
    final rnd = math.Random(top ? 3 : 9);
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 9; i++) {
      final y = rnd.nextDouble() * size.height;
      grain
        ..strokeWidth = 0.6 + rnd.nextDouble() * 1.1
        ..color = (rnd.nextBool() ? Colors.black : const Color(0xFFC08A55))
            .withValues(alpha: 0.10 + rnd.nextDouble() * 0.12);
      final path = Path()..moveTo(0, y);
      var x = 0.0;
      while (x < size.width) {
        final nx = x + 30 + rnd.nextDouble() * 60;
        path.quadraticBezierTo(
          x + (nx - x) / 2,
          y + (rnd.nextDouble() - 0.5) * 3,
          nx,
          y + (rnd.nextDouble() - 0.5) * 1.5,
        );
        x = nx;
      }
      canvas.drawPath(path, grain);
    }
    if (top) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, 1.2),
        Paint()..color = const Color(0xFFD2A06A).withValues(alpha: 0.45),
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - 1.5, size.width, 1.5),
        Paint()..color = Colors.black.withValues(alpha: 0.5),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WoodPainter oldDelegate) =>
      oldDelegate.top != top;
}

Matrix4 _wallTransform(Offset tilt) =>
    Matrix4.translationValues(tilt.dx * 1.2, tilt.dy * .8, 0);

class _TiltBuilder extends StatelessWidget {
  const _TiltBuilder({
    required this.transform,
    required this.child,
    this.lighting = false,
    this.source,
  });
  final Matrix4 Function(Offset) transform;
  final Widget child;
  final bool lighting;
  final ValueListenable<Offset>? source;

  @override
  Widget build(BuildContext context) {
    final ValueListenable<Offset>? tilt =
        source ??
        (lighting
            ? BookParallax.lightOf(context)
            : BookParallax.maybeOf(context));
    if (tilt == null) return child;
    return ValueListenableBuilder<Offset>(
      valueListenable: tilt,
      child: child,
      builder: (context, value, child) =>
          Transform(transform: transform(value), child: child),
    );
  }
}

class _BookSheen extends StatelessWidget {
  const _BookSheen({this.source});
  final ValueListenable<Offset>? source;

  @override
  Widget build(BuildContext context) {
    final ValueListenable<Offset>? tilt =
        source ?? BookParallax.lightOf(context);
    if (tilt == null) return const SizedBox.shrink();
    final lampOn = AppScope.of(context).libraryLamp;
    return CustomPaint(painter: _SheenPainter(tilt, lampOn));
  }
}

class _SheenPainter extends CustomPainter {
  _SheenPainter(this.tilt, this.lampOn) : super(repaint: tilt);
  final ValueListenable<Offset> tilt;
  final bool lampOn;

  @override
  void paint(Canvas canvas, Size size) {
    final v = tilt.value;
    final strength = math.max(v.dx.abs(), v.dy.abs()).clamp(0.0, 1.0);
    final alpha = (lampOn ? .045 : .015) + strength * (lampOn ? .16 : .06);
    final center = (v.dx * .65).clamp(-1.0, 1.0).toDouble();
    final rect = Offset.zero & size;
    final color = lampOn ? const Color(0xFFFFE2B0) : const Color(0xFFBBD5FF);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment(center - .65, -1 + v.dy * .2),
        end: Alignment(center + .65, 1 + v.dy * .2),
        colors: [
          color.withValues(alpha: 0),
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(2)), paint);
  }

  @override
  bool shouldRepaint(covariant _SheenPainter oldDelegate) =>
      oldDelegate.tilt != tilt || oldDelegate.lampOn != lampOn;
}

class _RockingTransform extends StatelessWidget {
  const _RockingTransform({required this.transform, required this.child});
  final Matrix4 Function(Offset) transform;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _RockClock.instance,
      child: child,
      builder: (context, child) =>
          Transform(transform: transform(Offset.zero), child: child),
    );
  }
}
