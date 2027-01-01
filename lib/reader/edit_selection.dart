import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class _EditScope extends InheritedWidget {
  const _EditScope({required this.area, required super.child});
  final _EditSelectionAreaState area;
  @override
  bool updateShouldNotify(covariant _EditScope oldWidget) =>
      oldWidget.area != area;
}

class EditableTextTarget extends StatefulWidget {
  const EditableTextTarget({
    super.key,
    required this.ranges,
    required this.child,
  });
  final Map<int, (int, int)> ranges;
  final Widget child;

  @override
  State<EditableTextTarget> createState() => _EditableTextTargetState();
}

class _EditableTextTargetState extends State<EditableTextTarget> {
  _EditSelectionAreaState? _area;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.dependOnInheritedWidgetOfExactType<_EditScope>()?.area;
    if (next != _area) {
      _area?._targets.remove(this);
      _area = next;
      _area?._targets.add(this);
    }
  }

  @override
  void dispose() {
    _area?._targets.remove(this);
    super.dispose();
  }

  RenderParagraph? _paragraph(RenderObject? object) {
    if (object == null) return null;
    if (object is RenderParagraph) return object;
    RenderParagraph? result;
    object.visitChildren((child) {
      result ??= _paragraph(child);
    });
    return result;
  }

  List<(int, Rect)> boxes() {
    if (!mounted) return [];
    final p = _paragraph(context.findRenderObject());
    if (p == null || !p.attached || !p.hasSize) return [];
    final out = <(int, Rect)>[];
    final length = p.text.toPlainText(includeSemanticsLabels: false).length;
    widget.ranges.forEach((word, range) {
      if (range.$2 > length || range.$2 <= range.$1) return;
      final bs = p.getBoxesForSelection(
        TextSelection(baseOffset: range.$1, extentOffset: range.$2),
      );
      for (final b in bs) {
        final r = b.toRect();
        if (r.width <= 0 || r.height <= 0) continue;
        out.add((word, MatrixUtils.transformRect(p.getTransformTo(null), r)));
      }
    });
    return out;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Tap to select, tap another word to extend, or drag across words.
class EditSelectionArea extends StatefulWidget {
  const EditSelectionArea({
    super.key,
    required this.enabled,
    required this.onWordTap,
    required this.onSelect,
    required this.child,
  });
  final bool enabled;
  final void Function(int word) onWordTap;
  final void Function(int start, int end) onSelect;
  final Widget child;

  @override
  State<EditSelectionArea> createState() => _EditSelectionAreaState();
}

class _EditSelectionAreaState extends State<EditSelectionArea> {
  final Set<_EditableTextTargetState> _targets = {};
  List<(int, Rect)> _boxes = [];
  int? _pointer;
  int? _anchor;
  int? _end;
  Offset _down = Offset.zero;
  bool _dragged = false;

  int? _nearest(Offset p, {double? maxDistance}) {
    int? best;
    var bestScore = double.infinity;
    for (final (word, r) in _boxes) {
      final dx = p.dx < r.left
          ? r.left - p.dx
          : p.dx > r.right
          ? p.dx - r.right
          : 0.0;
      final dy = p.dy < r.top
          ? r.top - p.dy
          : p.dy > r.bottom
          ? p.dy - r.bottom
          : 0.0;
      final score = dy * 4 + dx;
      if (maxDistance != null && (dx > maxDistance || dy > maxDistance))
        continue;
      if (score < bestScore) {
        bestScore = score;
        best = word;
      }
    }
    return best;
  }

  void _reset() {
    _pointer = null;
    _anchor = null;
    _end = null;
    _dragged = false;
  }

  void _publishDrag(Offset p) {
    final anchor = _anchor;
    final end = _nearest(p);
    if (anchor == null || end == null || end == _end) return;
    _end = end;
    widget.onSelect(math.min(anchor, end), math.max(anchor, end));
  }

  @override
  Widget build(BuildContext context) {
    return _EditScope(
      area: this,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (!widget.enabled || _pointer != null) return;
          _boxes = [for (final t in _targets) ...t.boxes()];
          final word = _nearest(e.position, maxDistance: 12);
          if (word == null) return;
          _pointer = e.pointer;
          _anchor = word;
          _down = e.position;
          _dragged = false;
        },
        onPointerMove: (e) {
          if (!widget.enabled || e.pointer != _pointer) return;
          if (!_dragged && (e.position - _down).distance >= 8) _dragged = true;
          if (_dragged) _publishDrag(e.position);
        },
        onPointerUp: (e) {
          if (e.pointer != _pointer) return;
          if (widget.enabled && _anchor != null) {
            if (_dragged) {
              _publishDrag(e.position);
            } else {
              widget.onWordTap(_anchor!);
            }
          }
          _reset();
        },
        onPointerCancel: (e) {
          if (e.pointer == _pointer) _reset();
        },
        child: widget.child,
      ),
    );
  }
}
