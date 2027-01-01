import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'inline_images.dart';
import 'edit_selection.dart';
import 'content.dart';
import 'layout.dart';
import 'liquid_highlight.dart';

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
    this.onReplaceImage,
    this.onEditWord,
    this.onEditSelect,
    this.onPlayNote,
    this.onToggleTask,
    this.onContentTap,
    this.showImageControls = true,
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
  final void Function(Block block)? onReplaceImage;
  final void Function(int word)? onEditWord;
  final void Function(int start, int end)? onEditSelect;
  final void Function(String note)? onPlayNote;
  final void Function(Block block)? onToggleTask;
  final ValueChanged<Offset>? onContentTap;
  final bool showImageControls;
}

class FragmentView extends StatefulWidget {
  const FragmentView({
    super.key,
    required this.fragment,
    required this.ctx,
    required this.number,
  });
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
        child: InlineLandscapeImage(
          index: b.imageIndex,
          height: m.imageHeight,
          showControls: ctx.showImageControls,
          onReplace: () => ctx.onReplaceImage?.call(b),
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
      return Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Material(
              color: p.isDark
                  ? const Color(0xFF20252B)
                  : p.text.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  b.taskDone = !b.taskDone;
                  ctx.onToggleTask?.call(b);
                  setState(() {});
                },
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    Icon(
                      b.taskDone
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      color: b.taskDone ? const Color(0xFF3DAA6D) : p.text,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        b.audioLabel ?? 'Task',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: T.bookFont,
                          fontSize: 16,
                          color: b.taskDone ? p.muted : p.text,
                          decoration: b.taskDone
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final spans = <InlineSpan>[];
    final ranges = <int, (int, int)>{};
    var offset = 0;
    final base = blockStyle(b, m, p);
    if (!f.continued && b.list != ListKind.none) {
      final marker = listMarker(b, widget.number);
      spans.add(TextSpan(text: marker, style: base));
      offset += marker.length;
    }
    for (var w = f.start; w < f.end; w++) {
      final ws = b.styles[w];
      final g = ctx.globalWord(f.block, w);
      final isActive = ctx.activeChunk != null && g == ctx.activeChunk;
      final isSel =
          ctx.selection != null &&
          g >= ctx.selection!.$1 &&
          g <= ctx.selection!.$2;
      Color? bg = ws.marker;
      if (isSel && ws.marker == null)
        bg = const Color(0xFF5AA9E6).withValues(alpha: p.isDark ? 0.55 : 0.40);
      var style = blockStyle(b, m, p, ws: ws);
      if (bg != null) {
        // keep text readable on dark backgrounds
        final lum = bg.computeLuminance();
        style = style.copyWith(
          backgroundColor: bg,
          color: lum > 0.45 ? const Color(0xFF1E1A14) : style.color,
        );
      }
      if (isSel && ws.marker != null) {
        final decorations = <TextDecoration>[
          TextDecoration.underline,
          if (ws.strike) TextDecoration.lineThrough,
        ];
        style = style.copyWith(
          decoration: TextDecoration.combine(decorations),
          decorationColor: const Color(0xFF1769AA),
          decorationThickness: 2,
        );
      }
      TapGestureRecognizer? rec;
      if (ctx.onWordTap != null && !ctx.editMode) {
        rec = TapGestureRecognizer();
        if (ctx.onContentTap != null) {
          rec.onTapUp = (details) => ctx.onContentTap!(details.globalPosition);
        } else {
          rec.onTap = () => ctx.onWordTap!(f.block, w);
        }
        _recognizers.add(rec);
      }
      if (isActive && !isSel) {
        style = style.copyWith(
          color: ctx.highlight.computeLuminance() > 0.45
              ? const Color(0xFF1E1A14)
              : style.color,
        );
      }
      final wordText = b.words[w] + (w < b.words.length - 1 ? ' ' : '');
      ranges[g] = (offset, offset + b.words[w].length);
      offset += wordText.length;
      spans.add(TextSpan(text: wordText, style: style, recognizer: rec));
      if (ws.audioNote != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Semantics(
              button: true,
              label: 'Play audio note',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ctx.onPlayNote?.call(ws.audioNote!),
                child: SizedBox(
                  width: 30,
                  height: 26,
                  child: Center(
                    child: Container(
                      width: 25,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: Color(0xFF286B9E),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.volume_up_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        offset += 1;
      }
    }

    TextAlign align =
        b.align ??
        (b.kind == BlockKind.chapter || b.kind == BlockKind.title
            ? TextAlign.center
            : TextAlign.left);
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
        padding: EdgeInsets.only(
          top: topPad,
          bottom: bottomPad,
          left: blockIndentPx(b),
        ),
        // Match the plain text measurement used for pagination.
        child: DefaultTextStyle(
          style: base,
          child: HighlightTextProbe(
            span: TextSpan(children: spans),
            align: align,
            ranges: ranges,
            fontSize: m.fontFor(b.kind),
            child: EditableTextTarget(
              ranges: ranges,
              child: Text.rich(TextSpan(children: spans), textAlign: align),
            ),
          ),
        ),
      ),
    );
  }
}

class _InsertCard extends StatelessWidget {
  const _InsertCard({
    required this.icon,
    required this.label,
    required this.palette,
  });
  final IconData icon;
  final String label;
  final ReadPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.isDark
            ? const Color(0xFF1D2228)
            : Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.rule),
      ),
      child: Row(
        children: [
          Icon(icon, color: palette.text),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: T.bookFont,
                color: palette.text,
                fontSize: 15,
              ),
            ),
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
    if (!continued && b.list != ListKind.none)
      spans.add(TextSpan(text: listMarker(b, 1), style: base));
    for (var w = s; w < e; w++) {
      spans.add(
        TextSpan(
          text: b.words[w] + (w < e - 1 ? ' ' : ''),
          style: blockStyle(b, m, m.palette, ws: b.styles[w]),
        ),
      );
      if (b.styles[w].audioNote != null) {
        spans.add(
          const WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: SizedBox(width: 30, height: 26),
          ),
        );
      }
    }
    final tp = TextPainter(
      text: TextSpan(children: spans),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
    );
    final notes = [
      for (var w = s; w < e; w++)
        if (b.styles[w].audioNote != null) w,
    ].length;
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
    tp.layout(maxWidth: width - blockIndentPx(b));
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
