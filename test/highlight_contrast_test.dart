import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:elibrary_design_preview/reader/highlight_contrast.dart';
import 'package:elibrary_design_preview/theme.dart';

void main() {
  test('every highlight colour meets WCAG AA in every reading theme', () {
    for (final theme in ReadTheme.values) {
      final p = ReadPalette.of(theme);
      for (final choice in highlightColors) {
        final h = readingHighlightColor(
          chosen: choice.color,
          page: p.page,
          isDark: p.isDark,
        );
        final bg = Color.alphaBlend(h, p.page);
        final ink = highlightTextColor(bg);
        final ratio = contrastRatio(ink, bg);
        var tailFailures = 0;
        var minTail = double.infinity;
        for (var i = 10; i <= 100; i++) {
          final strength = i / 100;
          final tailBg = Color.alphaBlend(
            h.withValues(alpha: h.a * strength),
            p.page,
          );
          final tailInk = highlightTailTextColor(
            highlight: h,
            page: p.page,
            original: p.text,
            strength: strength,
          );
          final c = contrastRatio(tailInk, tailBg);
          if (c < minTail) minTail = c;
          if (c < 4.5) tailFailures++;
        }
        // ignore: avoid_print
        print(
          [
            theme.name,
            choice.nameEn,
            h.a.toStringAsFixed(2),
            ink.toARGB32().toRadixString(16),
            ratio.toStringAsFixed(2),
            'tail failures',
            tailFailures,
            minTail.toStringAsFixed(2),
          ].join(' | '),
        );
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: [theme.name, choice.nameEn].join(' / '),
        );
      }
    }
  });
}
