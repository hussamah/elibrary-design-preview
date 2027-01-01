import 'dart:math' as math;
import 'dart:ui' as ui;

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

class PageCurlViewState extends State<PageCurlView> with SingleTickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  _Dir _dir = _Dir.none;
  bool _cornerBottom = true;
  Offset _touch = Offset.zero;
  Offset _start = Offset.zero;
  Size _size = Size.zero;
  bool _dragging = false;
  Animation<Offset>? _tween;
  VoidCallback? _afterAnim;

  static const _follow = 1.7;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (_tween != null) setState(() => _touch = _tween!.value);
    });
    _anim.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        final cb = _afterAnim;
        _afterAnim = null;
        _tween = null;
        cb?.call();
      }
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  bool get _busy => _anim.isAnimating;

  Offset _corner(_Dir d, bool bottom, Size s) => Offset(d == _Dir.next ? s.width : 0, bottom ? s.height : 0);

  /// Fully turned position of the corner (fold line reaches the far edge).
  Offset _done(_Dir d, bool bottom, Size s) =>
      Offset(d == _Dir.next ? -s.width : 2 * s.width, bottom ? s.height : 0);

  Offset _constrain(Offset p, _Dir d, Size s) {
    var x = p.dx;
    if (d == _Dir.next) x = x.clamp(-s.width, s.width);
    if (d == _Dir.prev) x = x.clamp(0.0, 2 * s.width);
    return Offset(x, p.dy.clamp(-s.height * 0.25, s.height * 1.25));
  }

  void _onStart(DragStartDetails e) {
    if (!widget.enabled || _busy) return;
    _start = e.localPosition;
  }

  void _onUpdate(DragUpdateDetails e) {
    if (!widget.enabled || _busy) return;
    final p = e.localPosition;
    if (!_dragging) {
      final dx = p.dx - _start.dx;
      if (dx.abs() < 6) return;
      final dir = dx < 0 ? _Dir.next : _Dir.prev;
      if (dir == _Dir.next && widget.index >= widget.pages.length - 1) return;
      if (dir == _Dir.prev && widget.index <= 0) return;
      _dir = dir;
      _cornerBottom = _start.dy > _size.height / 2;
      _dragging = true;
    }
    final c = _corner(_dir, _cornerBottom, _size);
    final delta = p - _start;
    // The corner follows the finger; vertical movement tilts the fold.
    final px = c.dx + delta.dx * _follow;
    final py = c.dy + delta.dy * 1.2;
    setState(() => _touch = _constrain(Offset(px, py), _dir, _size));
  }

  void _onEnd(DragEndDetails e) {
    if (!_dragging) return;
    _dragging = false;
    final vx = e.velocity.pixelsPerSecond.dx;
    final c = _corner(_dir, _cornerBottom, _size);
    final progress = (_touch.dx - c.dx).abs() / (2 * _size.width);
    final flingForward = _dir == _Dir.next ? vx < -500 : vx > 500;
    final flingBack = _dir == _Dir.next ? vx > 500 : vx < -500;
    final complete = flingForward || (!flingBack && progress > 0.3);
    _settle(complete);
  }

  void _settle(bool complete) {
    final s = _size;
    final dir = _dir;
    final target = complete ? _done(dir, _cornerBottom, s) : _corner(dir, _cornerBottom, s);
    _tween = Tween<Offset>(begin: _touch, end: target)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _afterAnim = () {
      setState(() => _dir = _Dir.none);
      if (complete) {
        widget.onIndexChanged(dir == _Dir.next ? widget.index + 1 : widget.index - 1);
      }
    };
    final dist = (target - _touch).distance / (2 * s.width);
    _anim.duration = Duration(milliseconds: (240 + 420 * dist.clamp(0.0, 1.0)).round());
    _anim.forward(from: 0);
  }

  /// Programmatic turn (edge taps, auto advance).
  void turn(bool next) {
    if (_busy || _dragging || _size == Size.zero) return;
    if (next && widget.index >= widget.pages.length - 1) return;
    if (!next && widget.index <= 0) return;
    final s = _size;
    _dir = next ? _Dir.next : _Dir.prev;
    _cornerBottom = true;
    final c = _corner(_dir, true, s);
    setState(() => _touch = c + Offset(next ? -3 : 3, -3));
    _settle(true);
  }

  void _onTapUp(TapUpDetails e) {
    if (_busy) return;
    final x = e.localPosition.dx;
    final w = _size.width;
    if (!widget.enabled) {
      widget.onTapCenter?.call();
      return;
    }
    if (x < w * 0.16) {
      turn(true);
    } else if (x > w * 0.84) {
      turn(false);
    } else {
      widget.onTapCenter?.call();
    }
  }

  Widget _page(int k) => Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))],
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
          child: CustomPaint(
            painter: _CurlOverlayPainter(
              touch: _touch,
              corner: _corner(_dir, _cornerBottom, _size),
              backColor: widget.backColor,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _size = Size(box.maxWidth, box.maxHeight);
      final i = widget.index;
      final pages = widget.pages;
      final children = <Widget>[];
      if (_dir == _Dir.none) {
        children.add(_page(i));
      } else if (_dir == _Dir.next) {
        if (i + 1 < pages.length) children.add(_page(i + 1));
        // flat part of the current page: away from the corner
        children.add(_clipped(i, true));
        children.add(_overlay());
      } else {
        children.add(_page(i));
        if (i - 1 >= 0) {
          // the returning previous page: its corner-side part lies flat
          children.add(_clipped(i - 1, false));
          children.add(_overlay());
        }
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onStart,
        onHorizontalDragUpdate: _onUpdate,
        onHorizontalDragEnd: _onEnd,
        onHorizontalDragCancel: () {
          if (_dragging) {
            _dragging = false;
            _settle(false);
          }
        },
        onTapUp: _onTapUp,
        child: Stack(clipBehavior: Clip.none, children: children),
      );
    });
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
  final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r)));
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
  _FoldClipper({required this.touch, required this.corner, required this.keepPositive, required this.radius});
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
      old.touch != touch || old.corner != corner || old.keepPositive != keepPositive;
}

class _CurlOverlayPainter extends CustomPainter {
  _CurlOverlayPainter({required this.touch, required this.corner, required this.backColor});
  final Offset touch;
  final Offset corner;
  final Color backColor;

  @override
  void paint(Canvas canvas, Size size) {
    final f = _Fold.compute(corner, touch);
    if (f == null) return;
    final rect = [Offset.zero, Offset(size.width, 0), Offset(size.width, size.height), Offset(0, size.height)];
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
        ..shader = ui.Gradient.linear(
          f.m,
          shadowEnd,
          [Colors.black.withValues(alpha: 0.30), Colors.black.withValues(alpha: 0.0)],
        ),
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
    final edges = [(rect[0], rect[1]), (rect[1], rect[2]), (rect[2], rect[3]), (rect[3], rect[0])];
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
