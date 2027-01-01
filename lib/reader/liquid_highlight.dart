import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class _Registry {
  final Set<_RenderProbe> probes = {};
}

class _Scope extends InheritedWidget {
  const _Scope({required this.registry, required super.child});
  final _Registry registry;

  @override
  bool updateShouldNotify(covariant _Scope oldWidget) =>
      oldWidget.registry != registry;
}

class HighlightTextProbe extends StatelessWidget {
  const HighlightTextProbe({
    super.key,
    required this.span,
    required this.align,
    required this.ranges,
    required this.fontSize,
    required this.child,
  });

  final InlineSpan span;
  final TextAlign align;
  final Map<int, (int, int)> ranges;
  final double fontSize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_Scope>();
    if (scope == null) return child;
    return _Probe(
      registry: scope.registry,
      span: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: [span],
      ),
      align: align,
      ranges: ranges,
      fontSize: fontSize,
      child: child,
    );
  }
}

class _Probe extends SingleChildRenderObjectWidget {
  const _Probe({
    required this.registry,
    required this.span,
    required this.align,
    required this.ranges,
    required this.fontSize,
    required super.child,
  });
  final _Registry registry;
  final InlineSpan span;
  final TextAlign align;
  final Map<int, (int, int)> ranges;
  final double fontSize;

  @override
  _RenderProbe createRenderObject(BuildContext context) =>
      _RenderProbe(registry, span, align, ranges, fontSize);

  @override
  void updateRenderObject(BuildContext context, _RenderProbe renderObject) {
    if (renderObject.registry != registry) {
      renderObject.registry.probes.remove(renderObject);
      renderObject.registry = registry;
      if (renderObject.attached) registry.probes.add(renderObject);
    }
    renderObject.span = span;
    renderObject.align = align;
    renderObject.ranges = ranges;
    renderObject.fontSize = fontSize;
  }
}

class _RenderProbe extends RenderProxyBox {
  _RenderProbe(
    this.registry,
    this.span,
    this.align,
    this.ranges,
    this.fontSize,
  );
  _Registry registry;
  InlineSpan span;
  TextAlign align;
  Map<int, (int, int)> ranges;
  double fontSize;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    registry.probes.add(this);
  }

  @override
  void detach() {
    registry.probes.remove(this);
    super.detach();
  }

  Rect? wordRect(int word, RenderBox ancestor) {
    final range = ranges[word];
    if (range == null || !hasSize) return null;
    final tp = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textAlign: align,
    );
    var notes = 0;
    span.visitChildren((child) {
      if (child is WidgetSpan) notes++;
      return true;
    });
    if (notes > 0) {
      tp.setPlaceholderDimensions(
        List.filled(
          notes,
          const PlaceholderDimensions(
            size: Size(30, 26),
            alignment: PlaceholderAlignment.middle,
          ),
        ),
      );
    }
    tp.layout(minWidth: size.width, maxWidth: size.width);
    final boxes = tp.getBoxesForSelection(
      TextSelection(baseOffset: range.$1, extentOffset: range.$2),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    if (boxes.isEmpty) {
      tp.dispose();
      return null;
    }
    var rect = boxes.first.toRect();
    for (final b in boxes.skip(1)) {
      final r = b.toRect();
      if ((r.center.dy - rect.center.dy).abs() < fontSize * 0.6) {
        rect = rect.expandToInclude(r);
      }
    }
    final baseline = tp.getOffsetForCaret(
      TextPosition(offset: range.$1),
      Rect.zero,
    );
    final metrics = tp.computeLineMetrics();
    var centerY = rect.center.dy;
    if (metrics.isNotEmpty) {
      var best = metrics.first;
      var bestDistance = double.infinity;
      for (final line in metrics) {
        final c = line.baseline - line.ascent + line.height / 2;
        final distance = (c - centerY).abs();
        if (distance < bestDistance) {
          bestDistance = distance;
          best = line;
        }
      }
      centerY = best.baseline - fontSize * 0.30;
    } else {
      centerY = baseline.dy;
    }
    tp.dispose();

    final height = fontSize * 1.32;
    final local = Rect.fromLTRB(
      rect.left - 3.0,
      centerY - height / 2,
      rect.right + 3.0,
      centerY + height / 2,
    );
    final transform = getTransformTo(ancestor);
    return MatrixUtils.transformRect(transform, local);
  }
}

class _Blob {
  const _Blob(this.rect, this.opacity);
  final Rect rect;
  final double opacity;
}

/// A single liquid highlight painted behind all text on one page.
class LiquidHighlightPage extends StatefulWidget {
  const LiquidHighlightPage({
    super.key,
    required this.activeWord,
    required this.color,
    required this.child,
  });
  final int? activeWord;
  final Color color;
  final Widget child;

  @override
  State<LiquidHighlightPage> createState() => _LiquidHighlightPageState();
}

class _LiquidHighlightPageState extends State<LiquidHighlightPage>
    with SingleTickerProviderStateMixin {
  final _Registry _registry = _Registry();
  late final AnimationController _anim;
  final _repaint = _Repaint();

  int? _word;
  Rect? _from;
  Rect? _to;
  bool _wrap = false;
  bool _pending = false;
  bool _visible = false;
  double _startOpacity = 1;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 230),
      value: 1,
    );
    _anim.addListener(_repaint.tick);
  }

  double _ease(double t) => Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
  double _lerp(double a, double b, double t) => a + (b - a) * t;

  List<_Blob> _blobs() {
    final t = _anim.value;
    final from = _from;
    final to = _to;
    if (!_visible && !_anim.isAnimating) return const [];

    if (to == null) {
      if (from == null) return const [];
      final e = _ease(t);
      final c = from.center;
      final r = Rect.fromCenter(
        center: c,
        width: from.width * (1 - .35 * e),
        height: from.height * (1 - .2 * e),
      );
      return [_Blob(r, _startOpacity * (1 - e))];
    }

    if (from == null) {
      final e = _ease(t);
      final r = Rect.fromLTRB(
        to.left,
        to.top,
        _lerp(to.left, to.right, .35 + .65 * e),
        to.bottom,
      );
      return [_Blob(r, e)];
    }

    if (_wrap) {
      final forward = to.center.dy >= from.center.dy;
      final out = _ease(t / .72);
      final inc = _ease((t - .28) / .72);
      final oldRect = forward
          ? Rect.fromLTRB(
              _lerp(from.left, from.right + 5, out),
              from.top,
              from.right + 5 * out,
              from.bottom,
            )
          : Rect.fromLTRB(
              from.left - 5 * out,
              from.top,
              _lerp(from.right, from.left - 5, out),
              from.bottom,
            );
      final newRect = forward
          ? Rect.fromLTRB(
              to.left - 4 * (1 - inc),
              to.top,
              _lerp(to.left - 4, to.right, inc),
              to.bottom,
            )
          : Rect.fromLTRB(
              _lerp(to.right + 4, to.left, inc),
              to.top,
              to.right + 4 * (1 - inc),
              to.bottom,
            );
      return [_Blob(oldRect, 1 - out), _Blob(newRect, inc)];
    }

    final lead = _ease(t / .7);
    final trail = _ease((t - .22) / .78);
    final vertical = _ease(t);
    final forward = to.center.dx >= from.center.dx;
    final left = _lerp(from.left, to.left, forward ? trail : lead);
    final right = _lerp(from.right, to.right, forward ? lead : trail);
    // A slight fluid thinning while the highlight stretches.
    final stretch = math.sin(math.pi * t) * .06;
    final top = _lerp(from.top, to.top, vertical);
    final bottom = _lerp(from.bottom, to.bottom, vertical);
    final inset = (bottom - top) * stretch / 2;
    return [
      _Blob(
        Rect.fromLTRB(
          math.min(left, right),
          top + inset,
          math.max(left, right),
          bottom - inset,
        ),
        1,
      ),
    ];
  }

  Rect? _currentRect() {
    final blobs = _blobs().where((b) => b.opacity > .01).toList();
    if (blobs.isEmpty) return null;
    blobs.sort((a, b) => b.opacity.compareTo(a.opacity));
    return blobs.first.rect;
  }

  void _scheduleMeasure() {
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (mounted) _measure();
    });
  }

  void _measure() {
    final ancestor = context.findRenderObject();
    if (ancestor is! RenderBox || !ancestor.attached || !ancestor.hasSize)
      return;
    final word = widget.activeWord;
    Rect? target;
    if (word != null) {
      for (final p in _registry.probes) {
        if (p.attached && p.ranges.containsKey(word)) {
          target = p.wordRect(word, ancestor);
          break;
        }
      }
    }
    final targetWord = target == null ? null : word;

    if (targetWord == _word) {
      if (target != null &&
          _to != null &&
          (target.topLeft - _to!.topLeft).distance < .4 &&
          (target.bottomRight - _to!.bottomRight).distance < .4) {
        return;
      }
      if (target != null && _to != null) {
        // Layout changed while the same word is highlighted.
        final delta = target.topLeft - _to!.topLeft;
        if (_from != null && _anim.isAnimating) {
          _from = _from!.shift(delta);
        }
        _to = target;
        _repaint.tick();
      }
      return;
    }

    final current = _currentRect();
    _word = targetWord;
    _from = current;
    _to = target;
    _startOpacity = 1;
    _wrap =
        current != null &&
        target != null &&
        (current.center.dy - target.center.dy).abs() >
            math.min(current.height, target.height) * .55;

    if (target == null && current == null) {
      _visible = false;
      _anim.value = 1;
      _repaint.tick();
      return;
    }
    _visible = target != null;
    _anim.duration = Duration(milliseconds: target == null ? 180 : 230);
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _anim.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    return _Scope(
      registry: _registry,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _LiquidPainter(this, widget.color, _repaint),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _Repaint extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _LiquidPainter extends CustomPainter {
  _LiquidPainter(this.state, this.color, Listenable repaint)
    : super(repaint: repaint);
  final _LiquidHighlightPageState state;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final blob in state._blobs()) {
      final r = blob.rect;
      if (blob.opacity <= .005 || r.width <= .1 || r.height <= .1) continue;
      final rr = RRect.fromRectAndRadius(
        r,
        Radius.circular(math.min(r.height / 2, r.width / 2)),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..color = color.withValues(alpha: color.a * blob.opacity * .45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..isAntiAlias = true
          ..color = color.withValues(alpha: color.a * blob.opacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .65),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.state != state;
}
