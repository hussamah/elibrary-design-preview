import 'package:flutter/material.dart';

const Color highlightDarkText = Color(0xFF1A1408);

double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

/// Choose readable text from the luminance of the composited highlight.
Color highlightTextColor(Color background) {
  if (background.computeLuminance() >= .179) {
    return contrastRatio(highlightDarkText, background) >= 4.5
        ? highlightDarkText
        : (contrastRatio(Colors.black, background) >=
                  contrastRatio(Colors.white, background)
              ? Colors.black
              : Colors.white);
  }
  return Colors.white;
}

Color readingHighlightColor({
  required Color chosen,
  required Color page,
  required bool isDark,
}) {
  if (!isDark) {
    return chosen.withValues(alpha: .65);
  }
  final bright = Color.lerp(chosen, Colors.white, .12)!;
  // The previous translucent dark-theme tint was too dark for near-black text.
  // Use a bright fill so text inside the highlight can switch to dark.
  for (var step = 80; step <= 100; step++) {
    final color = bright.withValues(alpha: step / 100);
    final bg = Color.alphaBlend(color, page);
    if (contrastRatio(highlightDarkText, bg) >= 4.7) return color;
  }
  return bright.withValues(alpha: 1);
}

Color highlightTailTextColor({
  required Color highlight,
  required Color page,
  required Color original,
  required double strength,
}) {
  final fullBackground = Color.alphaBlend(highlight, page);
  final full = highlightTextColor(fullBackground);
  if (strength >= .999) return full;

  final background = Color.alphaBlend(
    highlight.withValues(alpha: highlight.a * strength),
    page,
  );
  final fullDark = full.computeLuminance() < .5;
  final originalDark = original.computeLuminance() < .5;
  final fade = ((strength - .10) / .90).clamp(0.0, 1.0).toDouble();

  if (fullDark == originalDark) {
    final candidate = Color.lerp(original, full, fade)!;
    if (contrastRatio(candidate, background) >= 4.5) return candidate;
    return highlightTextColor(background);
  }

  // On dark pages, retain dark text over the bright part of the trail and
  // blend back to the original light text as the oldest end fades away.
  final luminance = background.computeLuminance();
  if (fullDark) {
    if (luminance >= .30) {
      final t = ((.34 - luminance) / .04).clamp(0.0, 1.0).toDouble();
      return Color.lerp(full, Colors.black, t)!;
    }
    if (luminance >= .10) {
      final t = ((.30 - luminance) / .20).clamp(0.0, 1.0).toDouble();
      final c = Color.lerp(
        Colors.black,
        Colors.white,
        Curves.easeInOut.transform(t),
      )!;
      if (contrastRatio(c, background) >= 4.5) return c;
      final extreme = luminance >= .179 ? Colors.black : Colors.white;
      if (contrastRatio(extreme, background) < 4.5) return extreme;
      var lo = 0.0;
      var hi = 1.0;
      for (var i = 0; i < 12; i++) {
        final mid = (lo + hi) / 2;
        if (contrastRatio(Color.lerp(c, extreme, mid)!, background) >= 4.5) {
          hi = mid;
        } else {
          lo = mid;
        }
      }
      return Color.lerp(c, extreme, hi)!;
    }
    final t = ((.10 - luminance) / .07).clamp(0.0, 1.0).toDouble();
    final c = Color.lerp(Colors.white, original, t)!;
    return contrastRatio(c, background) >= 4.5 ? c : Colors.white;
  }
  final c = Color.lerp(original, full, fade)!;
  return contrastRatio(c, background) >= 4.5
      ? c
      : highlightTextColor(background);
}
