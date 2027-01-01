import 'package:flutter/material.dart';

import '../theme.dart';
import 'content.dart';

class ReaderMetrics {
  const ReaderMetrics({required this.pageSize, required this.fontSize, required this.palette});
  final Size pageSize;
  final double fontSize;
  final ReadPalette palette;

  static const padH = 24.0;
  static const padTop = 26.0;
  static const padBottom = 40.0;

  double get textWidth => pageSize.width - padH * 2;
  double get contentHeight => pageSize.height - padTop - padBottom;

  double fontFor(BlockKind k) => switch (k) {
        BlockKind.chapter => fontSize * 0.78,
        BlockKind.title => fontSize * 1.55,
        BlockKind.subtitle => fontSize * 1.22,
        BlockKind.small => fontSize * 0.82,
        _ => fontSize,
      };

  double get imageHeight => (textWidth * 0.72).clamp(140.0, 300.0);
}

/// A slice of a block placed on a page.
class Fragment {
  Fragment(this.block, this.start, this.end, {this.continued = false});
  final int block;
  final int start; // word index inclusive
  final int end; // word index exclusive
  final bool continued;
}

TextStyle blockStyle(Block b, ReaderMetrics m, ReadPalette p, {WordStyle? ws}) {
  final size = m.fontFor(b.kind);
  var style = TextStyle(
    fontFamily: T.bookFont,
    fontSize: size,
    height: b.kind == BlockKind.title ? 1.2 : 1.62,
    color: p.text,
    fontWeight: FontWeight.w400,
  );
  switch (b.kind) {
    case BlockKind.chapter:
      style = style.copyWith(letterSpacing: 3, fontWeight: FontWeight.w500, color: p.muted, height: 1.3);
    case BlockKind.title:
      style = style.copyWith(fontWeight: FontWeight.w600, height: 1.25);
    case BlockKind.subtitle:
      style = style.copyWith(fontWeight: FontWeight.w600);
    case BlockKind.small:
      style = style.copyWith(color: p.muted);
    default:
      break;
  }
  if (ws != null) {
    final decos = <TextDecoration>[
      if (ws.underline) TextDecoration.underline,
      if (ws.strike) TextDecoration.lineThrough,
    ];
    style = style.copyWith(
      fontWeight: ws.bold ? FontWeight.w800 : null,
      fontStyle: ws.italic ? FontStyle.italic : null,
      decoration: decos.isEmpty ? null : TextDecoration.combine(decos),
      decorationColor: p.text,
    );
  }
  return style;
}

double blockIndentPx(Block b) => b.indent * 22.0 + (b.list != ListKind.none ? 22.0 : 0.0);

String listMarker(Block b, int number) => switch (b.list) {
      ListKind.bullet => '•  ',
      ListKind.numbered => '$number.  ',
      ListKind.none => '',
    };

/// Builds the spans for words [start, end) of a block.
List<InlineSpan> wordSpans(
  Block b,
  int blockIndex,
  int start,
  int end,
  ReaderMetrics m,
  ReadPalette p, {
  required int? activeChunk,
  required Color highlight,
  required (int, int)? selection,
  required bool editMode,
  void Function(int block, int word)? onWordTap,
  required int Function(int block, int word) globalWord,
}) {
  final spans = <InlineSpan>[];
  for (var w = start; w < end; w++) {
    final ws = b.styles[w];
    final g = globalWord(blockIndex, w);
    final isActive = activeChunk != null && g ~/ 3 == activeChunk;
    final isSel = selection != null && g >= selection.$1 && g <= selection.$2;
    Color? bg = ws.marker;
    if (isActive) bg = highlight;
    if (isSel) bg = const Color(0xFF6FB7F0).withValues(alpha: 0.45);
    final style = blockStyle(b, m, p, ws: ws).copyWith(
      backgroundColor: bg,
    );
    final text = b.words[w] + (w < b.words.length - 1 ? ' ' : '');
    spans.add(TextSpan(
      text: text,
      style: style,
      recognizer: null,
    ));
    if (onWordTap != null) {
      // recognizers are attached by caller through WidgetSpan? no; see ReaderText
    }
  }
  return spans;
}
