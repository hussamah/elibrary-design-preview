import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Page turning with a realistic page-curl that follows the finger.
///
/// The corner nearest the touch point is dragged along with the finger; the fold
/// is the perpendicular bisector between that corner and its dragged position.
/// LTR book: swipe left / tap the left edge -> next page.
class PageCurlView extends StatefulWidget {
  const PageCurlView({
    super.key,
    required this.pages,
    required this.index,
    required this.onIndexChanged,
    required this.backColor,
    this.enabled = true,
    this.onTapCenter,
    this.radius = 18,
  });

  final List<Widget> pages;
  final int index;
  final ValueChanged<int> onIndexChanged;
  final Color backColor;
  final bool enabled;
  final VoidCallback? onTapCenter;
  final double radius;

  @override
  State<PageCurlView> createState() => PageCurlViewState();
}

enum _Dir { none, next, prev }

class PageCurlViewState extends State<PageCurlView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );

  _Dir _dir = _Dir.none;
  bool _cornerBottom = true;
  Offset _touch = Offset.zero;
  Offset _start = Offset.zero;
  Offset _startGlobal = Offset.zero;
  Size _size = Size.zero;
  int? _pointer;
  int _turnIndex = 0;
  int? _autoDestination;
  bool automaticTurn = false;

  int get _nextIndex => automaticTurn && _autoDestination != null
      ? _autoDestination!
      : widget.index + 1;
  int get _prevIndex => automaticTurn && _autoDestination != null
      ? _autoDestination!
      : widget.index - 1;
  bool _dragging = false;
  bool _settling = false;
  VelocityTracker? _velocity;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;
  double _arc = 0;
  VoidCallback? _afterAnim;

  static const _threshold = 14.0;
  static const _edge = 0.35;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (!_settling) return;
      final t = Curves.easeOutCubic.transform(_anim.value);
      final p = Offset.lerp(_from, _to, t)!;
      setState(() => _touch = p + Offset(0, math.sin(math.pi * t) * _arc));
    });
    _anim.addStatusListener((s) {
      if (s == AnimationStatus.completed && _settling) {
        final cb = _afterAnim;
        _afterAnim = null;
        cb?.call();
        _settling = false;
      }
    });
  }

  @override
  void didUpdateWidget(covariant PageCurlView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) {
      _pointer = null;
      if (_dragging) {
        _dragging = false;
        _dir = _Dir.none;
      }
    }
    if (widget.index != oldWidget.index && !_settling && _dragging) {
      _pointer = null;
      _dragging = false;
      _dir = _Dir.none;
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  bool get isBusy => _busy || _dragging;
  bool get _busy => _settling || _anim.isAnimating;

  Offset _corner(_Dir d, bool bottom, Size s) =>
      Offset(d == _Dir.next ? s.width : 0, bottom ? s.height : 0);

  /// The dragged corner travels beyond the far edge so the whole page leaves;
  /// the painted curl itself is clipped to the page.
  Offset _done(_Dir d, bool bottom, Size s) =>
      Offset(d == _Dir.next ? -s.width : 2 * s.width, bottom ? s.height : 0);

  void _down(PointerDownEvent e) {
    if (!widget.enabled || _busy || _pointer != null) return;
    final p = e.localPosition;
    if (_size.isEmpty) return;
    if (p.dx > _size.width * _edge && p.dx < _size.width * (1 - _edge)) return;
    _pointer = e.pointer;
    _start = p;
    _startGlobal = e.position;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _busy) return;
    _velocity?.addPosition(e.timeStamp, e.position);
    final delta = e.position - _startGlobal;

    if (!_dragging) {
      // Lock vertical gestures to scrolling for the remainder of the pointer.
      if (delta.dy.abs() >= 12 && delta.dy.abs() > delta.dx.abs() * 1.2) {
        _pointer = null;
        return;
      }
      if (delta.distance < _threshold) return;
      if (delta.dx.abs() < _threshold ||
          delta.dx.abs() <= delta.dy.abs() * 1.3) {
        _pointer = null;
        return;
      }
      final fromRight = _start.dx >= _size.width * (1 - _edge);
      final fromLeft = _start.dx <= _size.width * _edge;
      _Dir dir = _Dir.none;
      if (fromRight && delta.dx < 0 && widget.index < widget.pages.length - 1)
        dir = _Dir.next;
      if (fromLeft && delta.dx > 0 && widget.index > 0) dir = _Dir.prev;
      if (dir == _Dir.none) {
        _pointer = null;
        return;
      }
      automaticTurn = false;
      _autoDestination = null;
      _dir = dir;
      _turnIndex = widget.index;
      _cornerBottom = _start.dy >= _size.height / 2;
      _dragging = true;
    }

    final c = _corner(_dir, _cornerBottom, _size);
    // The folded corner follows the finger one-to-one, within the page.
    var x = c.dx + delta.dx;
    var y = c.dy + delta.dy;
    x = x.clamp(0.0, _size.width);
    y = y.clamp(0.0, _size.height);
    setState(() => _touch = Offset(x, y));
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (!_dragging) return;
    _dragging = false;
    final elapsed = _velocity;
    var v = elapsed?.getVelocity().pixelsPerSecond ?? Offset.zero;
    final delta = e.position - _startGlobal;
    final sign = _dir == _Dir.next ? -1.0 : 1.0;
    final distance = delta.dx * sign;
    final speed = v.dx * sign;
    final mostlyHorizontal = v.dx.abs() > v.dy.abs();
    final fling = speed > 650 && mostlyHorizontal;
    final reverseFling = speed < -650 && mostlyHorizontal;
    final complete = !reverseFling && (distance > _size.width * 0.35 || fling);
    _settle(complete);
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_dragging) {
      _dragging = false;
      _settle(false);
    }
  }

  void _settle(bool complete, {double arc = 0}) {
    if (_busy || _dir == _Dir.none) return;
    final dir = _dir;
    final target = complete
        ? _done(dir, _cornerBottom, _size)
        : _corner(dir, _cornerBottom, _size);
    _from = _touch;
    _to = target;
    _arc = arc;
    _settling = true;
    final fromIndex = _turnIndex;
    _afterAnim = () {
      setState(() => _dir = _Dir.none);
      if (complete && widget.index == fromIndex) {
        final next = automaticTurn && _autoDestination != null
            ? _autoDestination!
            : dir == _Dir.next
            ? fromIndex + 1
            : fromIndex - 1;
        if (next >= 0 && next < widget.pages.length)
          widget.onIndexChanged(next);
      }
    };
    _anim.duration = const Duration(milliseconds: 620);
    _anim.forward(from: 0);
  }

  /// Programmatic turn (edge taps, auto advance).
  void turn(bool next, {bool automatic = false, int? destination}) {
    if (!widget.enabled || _busy || _dragging || _size == Size.zero) return;
    if (next && widget.index >= widget.pages.length - 1) return;
    if (!next && widget.index <= 0) return;
    automaticTurn = automatic;
    _autoDestination = automatic ? destination : null;
    _pointer = null;
    _dir = next ? _Dir.next : _Dir.prev;
    _turnIndex = widget.index;
    _cornerBottom = true;
    _touch = _corner(_dir, true, _size);
    _settle(true, arc: -_size.height * 0.14);
  }

  void cancelForJump() {
    _anim.stop();
    _afterAnim = null;
    _settling = false;
    _dragging = false;
    _pointer = null;
    if (_dir != _Dir.none) setState(() => _dir = _Dir.none);
  }

  void handleContentTap(Offset globalPosition) {
    final box = context.findRenderObject();
    if (box is RenderBox) _handleTap(box.globalToLocal(globalPosition));
  }

  void _onTapUp(TapUpDetails e) => _handleTap(e.localPosition);

  void _handleTap(Offset localPosition) {
    if (_busy || _dragging) return;
    final x = localPosition.dx;
    final w = _size.width;
    if (!widget.enabled) {
      widget.onTapCenter?.call();
      return;
    }
    if (x < w * 0.16) {
      turn(false);
    } else if (x > w * 0.84) {
      turn(true);
    } else {
      widget.onTapCenter?.call();
    }
  }

  Widget _page(int k) => Positioned.fill(
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: widget.pages[k],
      ),
    ),
  );

  Widget _clipped(int k, bool keepPositive) => Positioned.fill(
    child: ClipPath(
      clipper: _FoldClipper(
        touch: _touch,
        corner: _corner(_dir, _cornerBottom, _size),
        keepPositive: keepPositive,
        radius: widget.radius,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: widget.pages[k],
      ),
    ),
  );

  Widget _overlay() => Positioned.fill(
    child: IgnorePointer(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: CustomPaint(
          painter: _CurlOverlayPainter(
            touch: _touch,
            corner: _corner(_dir, _cornerBottom, _size),
            backColor: widget.backColor,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _size = Size(box.maxWidth, box.maxHeight);
        final i = widget.index;
        final pages = widget.pages;
        final children = <Widget>[];
        if (_dir == _Dir.none) {
          children.add(_page(i));
        } else if (_dir == _Dir.next) {
          if (_nextIndex < pages.length) children.add(_page(_nextIndex));
          // flat part of the current page: away from the corner
          children.add(_clipped(i, true));
          children.add(_overlay());
        } else {
          children.add(_page(i));
          if (_prevIndex >= 0) {
            // the returning previous page: its corner-side part lies flat
            children.add(_clipped(_prevIndex, false));
            children.add(_overlay());
          }
        }

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            child: Stack(clipBehavior: Clip.none, children: children),
          ),
        );
      },
    );
  }
}

class _Fold {
  _Fold(this.m, this.n);
  final Offset m;
  final Offset n;

  double side(Offset p) => (p.dx - m.dx) * n.dx + (p.dy - m.dy) * n.dy;

  static _Fold? compute(Offset corner, Offset touch) {
    final v = touch - corner;
    final len = v.distance;
    if (len < 1) return null;
    return _Fold((corner + touch) / 2, v / len);
  }

  Offset reflect(Offset p) => p - n * (2 * side(p));
}

List<Offset> _clipHalf(List<Offset> poly, _Fold f, bool keepPositive) {
  final out = <Offset>[];
  if (poly.isEmpty) return out;
  double sd(Offset p) => keepPositive ? f.side(p) : -f.side(p);
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    final da = sd(a), db = sd(b);
    if (da >= 0) out.add(a);
    if ((da >= 0) != (db >= 0)) {
      final t = da / (da - db);
      out.add(a + (b - a) * t);
    }
  }
  return out;
}

Path _polyPath(List<Offset> pts) {
  final p = Path();
  if (pts.isEmpty) return p;
  p.moveTo(pts.first.dx, pts.first.dy);
  for (final o in pts.skip(1)) {
    p.lineTo(o.dx, o.dy);
  }
  p.close();
  return p;
}

List<Offset> _rrectPoly(Size s, double r) {
  // Rounded rect approximated by a polygon.
  final path = Path()
    ..addRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r)));
  final pts = <Offset>[];
  for (final m in path.computeMetrics()) {
    final n = (m.length / 6).ceil();
    for (var i = 0; i < n; i++) {
      final t = m.getTangentForOffset(m.length * i / n);
      if (t != null) pts.add(t.position);
    }
  }
  return pts;
}

class _FoldClipper extends CustomClipper<Path> {
  _FoldClipper({
    required this.touch,
    required this.corner,
    required this.keepPositive,
    required this.radius,
  });
  final Offset touch;
  final Offset corner;
  final bool keepPositive;
  final double radius;

  @override
  Path getClip(Size size) {
    final f = _Fold.compute(corner, touch);
    final base = _rrectPoly(size, radius);
    if (f == null) return _polyPath(base);
    return _polyPath(_clipHalf(base, f, keepPositive));
  }

  @override
  bool shouldReclip(covariant _FoldClipper old) =>
      old.touch != touch ||
      old.corner != corner ||
      old.keepPositive != keepPositive;
}

class _CurlOverlayPainter extends CustomPainter {
  _CurlOverlayPainter({
    required this.touch,
    required this.corner,
    required this.backColor,
  });
  final Offset touch;
  final Offset corner;
  final Color backColor;

  @override
  void paint(Canvas canvas, Size size) {
    final f = _Fold.compute(corner, touch);
    if (f == null) return;
    final rect = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      Offset(0, size.height),
    ];
    final lifted = _clipHalf(rect, f, false);
    if (lifted.length < 3) return;
    final flap = lifted.map(f.reflect).toList();
    final flapPath = _polyPath(flap);

    // Shadow of the lifted sheet on the revealed page.
    canvas.save();
    canvas.clipPath(_polyPath(lifted));
    final shadowEnd = f.m - f.n * 26;
    canvas.drawRect(
      (Offset.zero & size).inflate(size.longestSide),
      Paint()
        ..shader = ui.Gradient.linear(f.m, shadowEnd, [
          Colors.black.withValues(alpha: 0.30),
          Colors.black.withValues(alpha: 0.0),
        ]),
    );
    canvas.restore();

    // Drop shadow of the flap.
    canvas.drawPath(
      flapPath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 12),
    );

    // Back of the paper.
    canvas.drawPath(flapPath, Paint()..color = backColor);

    // Cylindrical shading across the flap.
    canvas.save();
    canvas.clipPath(flapPath);
    var far = 1.0;
    for (final p in flap) {
      far = math.max(far, f.side(p));
    }
    canvas.drawRect(
      (Offset.zero & size).inflate(size.longestSide),
      Paint()
        ..shader = ui.Gradient.linear(
          f.m,
          f.m + f.n * far,
          [
            Colors.black.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0.45),
            Colors.white.withValues(alpha: 0.05),
            Colors.black.withValues(alpha: 0.14),
          ],
          const [0.0, 0.16, 0.55, 1.0],
        ),
    );
    canvas.restore();

    // Fold edge line.
    final seg = <Offset>[];
    final edges = [
      (rect[0], rect[1]),
      (rect[1], rect[2]),
      (rect[2], rect[3]),
      (rect[3], rect[0]),
    ];
    for (final e in edges) {
      final da = f.side(e.$1), db = f.side(e.$2);
      if ((da >= 0) != (db >= 0)) {
        final t = da / (da - db);
        seg.add(e.$1 + (e.$2 - e.$1) * t);
      }
    }
    if (seg.length >= 2) {
      canvas.drawLine(
        seg[0],
        seg[1],
        Paint()
          ..color = Colors.white.withValues(alpha: 0.30)
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CurlOverlayPainter old) =>
      old.touch != touch || old.corner != corner || old.backColor != backColor;
}
