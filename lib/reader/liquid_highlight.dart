import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'player_scroll.dart';
import 'highlight_contrast.dart';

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
    if (renderObject.span != span ||
        renderObject.align != align ||
        renderObject.fontSize != fontSize) {
      renderObject.clearOverlay();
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

  TextPainter? overlayPainter;
  Color? overlayOriginalColor;

  void clearOverlay() {
    overlayPainter?.dispose();
    overlayPainter = null;
  }

  @override
  void dispose() {
    clearOverlay();
    super.dispose();
  }

  RenderParagraph? get paragraph {
    RenderParagraph? result;
    void find(RenderObject object) {
      if (result != null) return;
      if (object is RenderParagraph) {
        result = object;
      } else {
        object.visitChildren(find);
      }
    }

    find(this);
    return result;
  }

  InlineSpan? _cachedSource;
  Size? _cachedParagraphSize;

  TextPainter? overlay(Color fallback) {
    final p = paragraph;
    if (p == null || !p.hasSize) return null;
    final source = p.text;
    if (overlayPainter != null &&
        _cachedSource == source &&
        _cachedParagraphSize == p.size) {
      return overlayPainter;
    }
    clearOverlay();

    Color original = fallback;
    void findColor(InlineSpan node) {
      final c = node.style?.color;
      if (c != null && c.a > 0) original = c;
    }

    findColor(source);
    if (source is TextSpan) {
      for (final child in source.children ?? const <InlineSpan>[]) {
        findColor(child);
        if (child is TextSpan) {
          for (final nested in child.children ?? const <InlineSpan>[]) {
            if (nested.style?.color != null) {
              findColor(nested);
              break;
            }
          }
        }
      }
    }

    var notes = 0;
    InlineSpan copy(InlineSpan node, bool preserve) {
      final bg = node.style?.backgroundColor;
      final keep = preserve || (bg != null && bg.a > 0);
      final ink = keep ? Colors.transparent : Colors.white;
      final style = (node.style ?? const TextStyle()).copyWith(
        foreground: Paint()..color = ink,
        backgroundColor: Colors.transparent,
        decorationColor: ink,
      );
      if (node is TextSpan) {
        return TextSpan(
          text: node.text,
          style: style,
          children: node.children?.map((c) => copy(c, keep)).toList(),
        );
      }
      if (node is WidgetSpan) {
        notes++;
        return WidgetSpan(
          alignment: node.alignment,
          baseline: node.baseline,
          child: node.child,
        );
      }
      return node;
    }

    final tp = TextPainter(
      text: copy(source, false),
      textDirection: p.textDirection,
      textAlign: p.textAlign,
      textScaler: p.textScaler,
      maxLines: p.maxLines,
      locale: p.locale,
      strutStyle: p.strutStyle,
      textWidthBasis: p.textWidthBasis,
      textHeightBehavior: p.textHeightBehavior,
    );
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
    tp.layout(minWidth: p.size.width, maxWidth: p.size.width);
    overlayPainter = tp;
    overlayOriginalColor = original;
    _cachedSource = source;
    _cachedParagraphSize = p.size;
    return tp;
  }

  @override
  void detach() {
    registry.probes.remove(this);
    super.detach();
  }

  final Map<int, Rect> _localCache = {};
  String? _cacheKey;

  Rect? wordRect(int word, RenderBox ancestor) {
    if (!hasSize) return null;
    final plain = span.toPlainText(includeSemanticsLabels: false);
    return _cached(word, ancestor, plain);
  }

  Rect? _cached(int word, RenderBox ancestor, String plain) {
    final key =
        plain +
        '|' +
        size.toString() +
        '|' +
        align.toString() +
        '|' +
        fontSize.toString() +
        '|' +
        ranges.toString();
    if (_cacheKey != key) {
      _cacheKey = key;
      _localCache.clear();
    }
    var local = _localCache[word];
    local ??= _measureLocal(word);
    if (local == null) return null;
    _localCache[word] = local;
    return MatrixUtils.transformRect(getTransformTo(ancestor), local);
  }

  Rect? _measureLocal(int word) {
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
    return Rect.fromLTRB(
      rect.left - 1.5,
      centerY - height / 2,
      rect.right + 1.5,
      centerY + height / 2,
    );
  }
}

class HighlightTimeline {
  const HighlightTimeline({
    required this.starts,
    required this.ends,
    required this.position,
    required this.seekGeneration,
  });
  final List<double> starts;
  final List<double> ends;
  final double Function() position;
  final int seekGeneration;

  int wordAt(double time) {
    var lo = 0;
    var hi = starts.length - 1;
    var result = -1;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (starts[mid] <= time) {
        result = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return result;
  }
}

class _FillWord {
  _FillWord(this.index, this.rect, this.start, this.line);
  final int index;
  final Rect rect;
  final double start;
  final int line;
  double get end => start + rect.width;
}

class _FillSegment {
  _FillSegment({
    required this.rect,
    required this.from,
    required this.to,
    required this.total,
  });
  final Rect rect;
  final double from;
  final double to;
  final double total;
}

/// A continuous highlight driven by the audio position on every frame.
class LiquidHighlightPage extends StatefulWidget {
  const LiquidHighlightPage({
    super.key,
    required this.activeWord,
    required this.color,
    required this.child,
    this.playing = true,
    this.enabled = false,
    this.timeline,
    this.pageColor = Colors.white,
    this.textColor = const Color(0xFF1A1408),
  });

  final int? activeWord;
  final Color color;
  final Widget child;
  final bool playing;
  final bool enabled;
  final HighlightTimeline? timeline;
  final Color pageColor;
  final Color textColor;

  @override
  State<LiquidHighlightPage> createState() => _LiquidHighlightPageState();
}

class _LiquidHighlightPageState extends State<LiquidHighlightPage>
    with SingleTickerProviderStateMixin {
  static const _trailSeconds = 1.35;
  final _Registry _registry = _Registry();
  late final Ticker _ticker;
  final _repaint = _Repaint();
  Map<int, _RenderProbe> _owners = {};
  final Map<int, Rect?> _rects = {};
  int? _firstWord;
  int? _lastWord;
  bool _pending = false;
  bool _ready = false;
  bool _reduced = false;
  double? _lastTick;
  double _time = 0;
  double _pauseMix = 0;
  int? _seek;
  bool _hasTime = false;
  List<_FillSegment> _segments = [];
  double _strongFrom = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final now = elapsed.inMicroseconds / 1000000.0;
      final dt = _lastTick == null
          ? 0.0
          : (now - _lastTick!).clamp(0.0, .1).toDouble();
      _lastTick = now;
      _update(dt);
    });
  }

  Rect? _rect(int word) {
    if (_rects.containsKey(word)) return _rects[word];
    final ancestor = context.findRenderObject();
    final probe = _owners[word];
    Rect? result;
    if (ancestor is RenderBox &&
        ancestor.attached &&
        ancestor.hasSize &&
        probe != null &&
        probe.attached &&
        probe.hasSize) {
      result = probe.wordRect(word, ancestor);
    }
    _rects[word] = result;
    return result;
  }

  bool _sameLine(Rect a, Rect b) =>
      (a.center.dy - b.center.dy).abs() < math.min(a.height, b.height) * .55 &&
      b.left >= a.left - 1;

  void _scheduleMeasure() {
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (!mounted) return;
      final ancestor = context.findRenderObject();
      if (ancestor is! RenderBox || !ancestor.attached || !ancestor.hasSize) {
        return;
      }
      _owners = {};
      _firstWord = null;
      _lastWord = null;
      for (final p in _registry.probes) {
        if (!p.attached) continue;
        for (final word in p.ranges.keys) {
          _owners[word] = p;
          if (_firstWord == null || word < _firstWord!) _firstWord = word;
          if (_lastWord == null || word > _lastWord!) _lastWord = word;
        }
      }
      _rects.clear();
      _ready = true;
      final active = widget.activeWord;
      final activeRect = active == null ? null : _rect(active);
      PlayerScrollScope.report(
        context,
        ancestor,
        activeRect == null ? null : active,
        activeRect,
      );
      _update(0);
    });
  }

  void _update(double dt) {
    if (!_ready || !mounted) return;
    final timeline = widget.timeline;
    if (!widget.enabled ||
        timeline == null ||
        timeline.starts.isEmpty ||
        _firstWord == null ||
        _lastWord == null) {
      _segments = [];
      if (_ticker.isActive) _ticker.stop();
      _repaint.tick();
      return;
    }

    final raw = timeline.position();
    if (!_hasTime || _seek != timeline.seekGeneration) {
      _time = raw;
      _hasTime = true;
      _seek = timeline.seekGeneration;
      _pauseMix = widget.playing ? 0 : 1;
    } else if (widget.playing) {
      final diff = raw - _time;
      if (diff >= 0 || diff < -.25) _time = raw;
    }

    if (widget.playing) {
      _pauseMix = math.max(0.0, _pauseMix - dt / .65);
    } else {
      _pauseMix = math.min(1.0, _pauseMix + dt / .85);
    }

    _render(timeline);
    _repaint.tick();

    final current = timeline.wordAt(_time);
    final relevant =
        current >= _firstWord! - 1 &&
        _time <=
            timeline.ends[_lastWord!.clamp(0, timeline.ends.length - 1)] +
                _trailSeconds +
                .1;
    final needsFrames =
        relevant && (widget.playing || (_pauseMix < 1 && !_reduced));
    if (needsFrames && !_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    } else if (!needsFrames && _ticker.isActive) {
      _ticker.stop();
    }
  }

  double _at(List<_FillWord> words, HighlightTimeline t, double time) {
    if (words.isEmpty) return 0;
    final first = words.first;
    final last = words.last;
    if (time <= t.starts[first.index]) return first.start;

    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final start = t.starts[w.index];
      final hasNext = i + 1 < words.length && words[i + 1].index == w.index + 1;
      final hasFollowingWord = w.index + 1 < t.starts.length;
      final nextStart = hasFollowingWord
          ? t.starts[w.index + 1]
          : double.infinity;
      if (time >= nextStart && i + 1 < words.length) continue;

      var end = math.max(start, t.ends[w.index]);
      if (nextStart.isFinite) end = math.min(end, nextStart);

      final sameNext = hasNext && words[i + 1].line == w.line;
      final gapWidth = hasNext
          ? math.max(0.0, words[i + 1].start - w.end)
          : 0.0;

      // If speech has no gap between words, reserve a brief blend at the end
      // of the word so the fill glides continuously across the space.
      var wordEnd = end;
      if (sameNext && gapWidth > .1 && nextStart - end < .025) {
        wordEnd = math.max(start, end - math.min(.065, (end - start) * .22));
      }

      if (time < wordEnd && wordEnd > start) {
        final u = ((time - start) / (wordEnd - start)).clamp(0.0, 1.0);
        return w.start + w.rect.width * u;
      }

      if (sameNext) {
        final next = words[i + 1];
        final available = nextStart - wordEnd;
        if (available <= 0) return time >= nextStart ? next.start : w.end;
        // Cross short spaces during the actual gap. During a long silence,
        // glide across the space and wait for the next spoken word.
        final duration = math.min(available, .22);
        final u = ((time - wordEnd) / duration).clamp(0.0, 1.0);
        return w.end + (next.start - w.end) * u;
      }

      if (time < nextStart) return w.end;
      if (hasNext) return words[i + 1].start;
      return w.end;
    }
    return last.end;
  }

  void _render(HighlightTimeline t) {
    final current = t.wordAt(_time);
    if (current < 0) {
      _segments = [];
      return;
    }

    final firstPage = _firstWord!;
    final lastPage = math.min(_lastWord!, t.starts.length - 1);
    final tailTime = _time - _trailSeconds;
    var tailWord = t.wordAt(tailTime);
    if (tailWord < 0) tailWord = 0;

    if (current < firstPage ||
        tailWord > lastPage ||
        (current > lastPage && !_playingEnough(t, lastPage))) {
      _segments = [];
      return;
    }

    final from = math.max(firstPage, tailWord - 1);
    final to = math.min(lastPage, current + 1);
    if (to < from) {
      _segments = [];
      return;
    }

    final words = <_FillWord>[];
    final lines = <_FillLine>[];
    for (var i = from; i <= to; i++) {
      final r = _rect(i);
      if (r == null) continue;
      if (words.isEmpty) {
        lines.add(_FillLine(r, 0));
        words.add(_FillWord(i, r, 0, 0));
        continue;
      }
      final prev = words.last;
      final line = lines.last;
      if (_sameLine(prev.rect, r)) {
        final xDelta = math.max(prev.rect.width, r.left - prev.rect.left);
        final start = prev.start + xDelta;
        words.add(_FillWord(i, r, start, lines.length - 1));
        line.end = start + r.width;
      } else {
        lines.add(_FillLine(r, prev.end));
        words.add(_FillWord(i, r, prev.end, lines.length - 1));
      }
    }
    if (words.isEmpty) {
      _segments = [];
      return;
    }

    double head;
    double tail;
    if (_reduced) {
      final index = words.indexWhere((w) => w.index == current);
      if (index < 0) {
        _segments = [];
        return;
      }
      head = words[index].end;
      tail = words[index].start;
    } else {
      head = _at(words, t, _time);
      final normalTail = _at(words, t, tailTime);
      double pauseTarget;
      if (current > lastPage) {
        pauseTarget = words.last.end;
      } else {
        final w = words.where((w) => w.index == current).firstOrNull;
        pauseTarget = w?.start ?? normalTail;
      }
      final mix = Curves.easeInOut.transform(_pauseMix.clamp(0.0, 1.0));
      tail =
          normalTail + (math.max(normalTail, pauseTarget) - normalTail) * mix;
      tail = math.min(tail, head);
    }

    final total = head - tail;
    if (total <= .1) {
      _segments = [];
      return;
    }

    // Keep the current word and the preceding word at full strength.
    // Only the older end of the trail fades out.
    final strongIndex = current - 1;
    double strongStart = tail;
    final strongWord = words.where((w) => w.index == strongIndex).firstOrNull;
    if (strongWord != null) {
      strongStart = strongWord.start;
    } else {
      final currentWord = words.where((w) => w.index == current).firstOrNull;
      strongStart = currentWord?.start ?? words.first.start;
      if (words.first.index < (currentWord?.index ?? current)) {
        strongStart = words.first.start;
      }
    }
    _strongFrom = ((strongStart - tail) / total).clamp(0.0, 1.0).toDouble();

    final segments = <_FillSegment>[];
    for (final line in lines) {
      final lo = math.max(tail, line.start);
      final hi = math.min(head, line.end);
      if (hi - lo <= .1) continue;
      segments.add(
        _FillSegment(
          rect: Rect.fromLTRB(
            line.x + lo - line.start,
            line.top,
            line.x + hi - line.start,
            line.bottom,
          ),
          from: (lo - tail) / total,
          to: (hi - tail) / total,
          total: total,
        ),
      );
    }
    _segments = segments;
  }

  bool _playingEnough(HighlightTimeline t, int lastPage) =>
      _time - t.ends[lastPage] < _trailSeconds;

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _reduced = MediaQuery.disableAnimationsOf(context);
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
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ContrastTextPainter(this, _repaint),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FillLine {
  _FillLine(Rect r, this.start)
    : x = r.left,
      top = r.top,
      bottom = r.bottom,
      end = start + r.width;
  final double x;
  final double top;
  final double bottom;
  final double start;
  double end;
}

class _Repaint extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _LiquidPainter extends CustomPainter {
  _LiquidPainter(this.state, this.color, Listenable repaint)
    : super(repaint: repaint);
  final _LiquidHighlightPageState state;
  final Color color;

  double _alpha(double u) {
    final end = state._strongFrom;
    if (end <= 0 || u >= end) return 1;
    final t = (u / end).clamp(0.0, 1.0);
    return .10 + .90 * Curves.easeInOut.transform(t.toDouble());
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final segment in state._segments) {
      final r = segment.rect;
      if (r.width <= .1 || r.height <= .1) continue;
      final radius = math.min(3.5, math.min(r.width / 2, r.height / 2));
      final points = <double>[
        segment.from,
        for (final p in [
          state._strongFrom * .25,
          state._strongFrom * .5,
          state._strongFrom * .75,
          state._strongFrom,
        ])
          if (p > segment.from && p < segment.to) p,
        segment.to,
      ];
      final span = segment.to - segment.from;
      final paint = Paint()
        ..isAntiAlias = true
        ..shader = ui.Gradient.linear(
          Offset(r.left, r.center.dy),
          Offset(r.right, r.center.dy),
          [
            for (final p in points)
              color.withValues(alpha: color.a * _alpha(p)),
          ],
          [for (final p in points) ((p - segment.from) / span).clamp(0.0, 1.0)],
        );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(radius)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.state != state;
}

/// Paints a second text layer clipped to the same geometry as the highlight.
class _ContrastTextPainter extends CustomPainter {
  _ContrastTextPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _LiquidHighlightPageState state;

  @override
  void paint(Canvas canvas, Size size) {
    if (!state.widget.enabled || state._segments.isEmpty || !state.mounted) {
      return;
    }
    final ancestor = state.context.findRenderObject();
    if (ancestor is! RenderBox || !ancestor.attached) return;
    final highlight = state.widget.color;

    for (final probe in state._registry.probes) {
      if (!probe.attached || !probe.hasSize) continue;
      final paragraph = probe.paragraph;
      if (paragraph == null || !paragraph.attached || !paragraph.hasSize) {
        continue;
      }
      final bounds = MatrixUtils.transformRect(
        paragraph.getTransformTo(ancestor),
        Offset.zero & paragraph.size,
      );

      for (final segment in state._segments) {
        final r = segment.rect;
        if (r.width <= .1 || r.height <= .1 || !bounds.overlaps(r)) continue;
        final tp = probe.overlay(state.widget.textColor);
        if (tp == null) continue;
        final original = probe.overlayOriginalColor ?? state.widget.textColor;
        final radius = math.min(3.5, math.min(r.width / 2, r.height / 2));

        // Sample densely across the fading tail so text colour follows its
        // background. The leading part remains a single high-contrast colour.
        final values = <double>[segment.from];
        if (segment.from < state._strongFrom) {
          final end = math.min(segment.to, state._strongFrom);
          final count = math.max(2, (r.width / 3).ceil()).clamp(2, 160);
          for (var i = 1; i <= count; i++) {
            final v = segment.from + (end - segment.from) * i / count;
            if (v > values.last && v < segment.to) values.add(v);
          }
        }
        values.add(segment.to);
        final span = segment.to - segment.from;

        Color ink(double u) {
          final end = state._strongFrom;
          double strength = 1;
          if (end > 0 && u < end) {
            final t = (u / end).clamp(0.0, 1.0);
            strength = .10 + .90 * Curves.easeInOut.transform(t.toDouble());
          }
          return highlightTailTextColor(
            highlight: highlight,
            page: state.widget.pageColor,
            original: original,
            strength: strength,
          );
        }

        canvas.save();
        canvas.clipRRect(
          RRect.fromRectAndRadius(r, Radius.circular(radius)),
          doAntiAlias: true,
        );
        canvas.saveLayer(r, Paint());
        canvas.save();
        canvas.transform(paragraph.getTransformTo(ancestor).storage);
        tp.paint(canvas, Offset.zero);
        canvas.restore();
        canvas.drawRect(
          r,
          Paint()
            ..blendMode = BlendMode.srcIn
            ..shader = ui.Gradient.linear(
              Offset(r.left, r.center.dy),
              Offset(r.right, r.center.dy),
              [for (final v in values) ink(v)],
              [
                for (final v in values)
                  ((v - segment.from) / span).clamp(0.0, 1.0),
              ],
            ),
        );
        canvas.restore();
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ContrastTextPainter oldDelegate) => true;
}
