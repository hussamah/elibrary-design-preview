import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'content.dart';
import 'layout.dart';

/// Context shared by all fragments for painting and interaction.
class ReaderPaintContext {
  ReaderPaintContext({
    required this.metrics,
    required this.palette,
    required this.highlight,
    required this.activeChunk,
    required this.selection,
    required this.editMode,
    required this.globalWord,
    required this.onWordTap,
    required this.blocks,
  });

  final ReaderMetrics metrics;
  final ReadPalette palette;
  final Color highlight;
  final int? activeChunk;
  final (int, int)? selection;
  final bool editMode;
  final int Function(int block, int word) globalWord;
  final void Function(int block, int word)? onWordTap;
  final List<Block> blocks;
}

class FragmentView extends StatefulWidget {
  const FragmentView({super.key, required this.fragment, required this.ctx, required this.number});
  final Fragment fragment;
  final ReaderPaintContext ctx;
  final int number; // list number

  @override
  State<FragmentView> createState() => _FragmentViewState();
}

class _FragmentViewState extends State<FragmentView> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final ctx = widget.ctx;
    final f = widget.fragment;
    final b = ctx.blocks[f.block];
    final m = ctx.metrics;
    final p = ctx.palette;

    if (b.kind == BlockKind.image) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: m.imageHeight,
            width: double.infinity,
            color: p.isDark ? const Color(0xFFE8E2D6) : const Color(0xFFFBF8F1),
            padding: const EdgeInsets.all(10),
            child: Image.asset(
              'assets/images/alice_tenniel.png',
              fit: BoxFit.contain,
              semanticLabel: 'Alice with the bottle labelled Drink Me, illustration by John Tenniel',
            ),
          ),
        ),
      );
    }
    if (b.kind == BlockKind.audio) {
      return _InsertCard(
        icon: Icons.graphic_eq_rounded,
        label: b.audioLabel ?? 'Audio clip',
        palette: p,
      );
    }
    if (b.kind == BlockKind.task) {
      return _InsertCard(icon: Icons.check_circle_outline_rounded, label: b.audioLabel ?? 'Task', palette: p);
    }

    final spans = <InlineSpan>[];
    final base = blockStyle(b, m, p);
    if (!f.continued && b.list != ListKind.none) {
      spans.add(TextSpan(text: listMarker(b, widget.number), style: base));
    }
    for (var w = f.start; w < f.end; w++) {
      final ws = b.styles[w];
      final g = ctx.globalWord(f.block, w);
      final isActive = ctx.activeChunk != null && g ~/ 3 == ctx.activeChunk;
      final isSel = ctx.selection != null && g >= ctx.selection!.$1 && g <= ctx.selection!.$2;
      Color? bg = ws.marker;
      if (isActive) bg = ctx.highlight;
      if (isSel) bg = const Color(0xFF5AA9E6).withValues(alpha: p.isDark ? 0.55 : 0.40);
      var style = blockStyle(b, m, p, ws: ws);
      if (bg != null) {
        // keep text readable on dark backgrounds
        final lum = bg.computeLuminance();
        style = style.copyWith(
          backgroundColor: bg,
          color: lum > 0.45 ? const Color(0xFF1E1A14) : style.color,
        );
      }
      TapGestureRecognizer? rec;
      if (ctx.onWordTap != null) {
        rec = TapGestureRecognizer()..onTap = () => ctx.onWordTap!(f.block, w);
        _recognizers.add(rec);
      }
      spans.add(TextSpan(
        text: b.words[w] + (w < b.words.length - 1 && w < f.end - 1 ? ' ' : (w < b.words.length - 1 ? ' ' : '')),
        style: style,
        recognizer: rec,
      ));
    }

    TextAlign align = b.align ??
        (b.kind == BlockKind.chapter || b.kind == BlockKind.title ? TextAlign.center : TextAlign.left);
    if (b.kind == BlockKind.chapter || b.kind == BlockKind.title) {
      align = b.align ?? TextAlign.center;
    }

    final topPad = f.continued
        ? 0.0
        : switch (b.kind) {
            BlockKind.chapter => 6.0,
            BlockKind.title => 4.0,
            BlockKind.subtitle => 14.0,
            _ => 0.0,
          };
    final bottomPad = switch (b.kind) {
      BlockKind.chapter => 2.0,
      BlockKind.title => 20.0,
      BlockKind.subtitle => 8.0,
      _ => m.fontSize * 0.75,
    };

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.only(top: topPad, bottom: bottomPad, left: blockIndentPx(b)),
        // Match the plain text measurement used for pagination.
        child: DefaultTextStyle(
          style: base,
          child: Text.rich(
            TextSpan(children: spans),
            textAlign: align,
          ),
        ),
      ),
    );
  }
}

class _InsertCard extends StatelessWidget {
  const _InsertCard({required this.icon, required this.label, required this.palette});
  final IconData icon;
  final String label;
  final ReadPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.isDark ? const Color(0xFF1D2228) : Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.rule),
      ),
      child: Row(
        children: [
          Icon(icon, color: palette.text),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                textDirection: TextDirection.ltr,
                style: TextStyle(fontFamily: T.bookFont, color: palette.text, fontSize: 15)),
          ),
        ],
      ),
    );
  }
}

/// Measures and splits blocks into pages.
List<List<Fragment>> paginate(List<Block> blocks, ReaderMetrics m) {
  final pages = <List<Fragment>>[];
  var current = <Fragment>[];
  var used = 0.0;
  final maxH = m.contentHeight;
  final width = m.textWidth;

  double measure(Block b, int s, int e, bool continued) {
    if (b.kind == BlockKind.image) return m.imageHeight + 28;
    if (b.kind == BlockKind.audio || b.kind == BlockKind.task) return 64;
    final base = blockStyle(b, m, m.palette);
    final spans = <InlineSpan>[];
    if (!continued && b.list != ListKind.none) spans.add(TextSpan(text: listMarker(b, 1), style: base));
    for (var w = s; w < e; w++) {
      spans.add(TextSpan(text: b.words[w] + (w < e - 1 ? ' ' : ''), style: blockStyle(b, m, m.palette, ws: b.styles[w])));
    }
    final tp = TextPainter(
      text: TextSpan(children: spans),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
    )..layout(maxWidth: width - blockIndentPx(b));
    final topPad = continued
        ? 0.0
        : switch (b.kind) {
            BlockKind.chapter => 6.0,
            BlockKind.title => 4.0,
            BlockKind.subtitle => 14.0,
            _ => 0.0,
          };
    final bottomPad = switch (b.kind) {
      BlockKind.chapter => 2.0,
      BlockKind.title => 20.0,
      BlockKind.subtitle => 8.0,
      _ => m.fontSize * 0.75,
    };
    return tp.height + topPad + bottomPad;
  }

  void newPage() {
    if (current.isNotEmpty) pages.add(current);
    current = <Fragment>[];
    used = 0;
  }

  for (var bi = 0; bi < blocks.length; bi++) {
    final b = blocks[bi];
    if (!b.isText) {
      final h = measure(b, 0, 0, false);
      if (used + h > maxH && current.isNotEmpty) newPage();
      current.add(Fragment(bi, 0, 0));
      used += h;
      continue;
    }
    var start = 0;
    var continued = false;
    final n = b.words.length;
    if (n == 0) continue;
    while (start < n) {
      final remaining = maxH - used;
      final full = measure(b, start, n, continued);
      if (full <= remaining) {
        current.add(Fragment(bi, start, n, continued: continued));
        used += full;
        break;
      }
      // binary search largest end that fits
      var lo = start, hi = n, best = start;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        if (mid == start) {
          lo = mid + 1;
          continue;
        }
        if (measure(b, start, mid, continued) <= remaining) {
          best = mid;
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
      }
      if (best == start) {
        if (current.isEmpty) {
          // force at least one word
          best = start + 1;
          current.add(Fragment(bi, start, best, continued: continued));
          start = best;
          continued = true;
          newPage();
          continue;
        }
        newPage();
        continue;
      }
      // avoid leaving a heading alone at bottom: if heading and nothing else, ok
      current.add(Fragment(bi, start, best, continued: continued));
      start = best;
      continued = true;
      newPage();
    }
  }
  if (current.isNotEmpty) pages.add(current);
  if (pages.isEmpty) pages.add([]);
  return pages;
}
