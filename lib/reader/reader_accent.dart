import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme.dart';

class ReaderAccentController extends ChangeNotifier {
  Color color = highlightColors.first.color;
  Color _from = highlightColors.first.color;
  Color _to = highlightColors.first.color;
  Ticker? _ticker;

  void animateTo(Color target) {
    if (target == _to) return;
    _ticker?.dispose();
    _ticker = null;
    _from = color;
    _to = target;
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    if (features.disableAnimations) {
      color = target;
      notifyListeners();
      return;
    }
    const duration = 350000;
    _ticker = Ticker((elapsed) {
      final t = (elapsed.inMicroseconds / duration).clamp(0.0, 1.0).toDouble();
      color = Color.lerp(_from, _to, Curves.easeInOutCubic.transform(t))!;
      if (t >= 1) {
        color = _to;
        _ticker?.stop();
      }
      notifyListeners();
    })..start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }
}

class ReaderAccent extends InheritedNotifier<ReaderAccentController> {
  const ReaderAccent({
    super.key,
    required ReaderAccentController controller,
    required super.child,
  }) : super(notifier: controller);

  static Color of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ReaderAccent>()
          ?.notifier
          ?.color ??
      highlightColors.first.color;

  static Color on(Color background) {
    final l = background.computeLuminance();
    const dark = Color(0xFF1A1408);
    final darkL = dark.computeLuminance();
    final darkContrast = (l + .05) / (darkL + .05);
    final lightContrast = 1.05 / (l + .05);
    return darkContrast >= 4.5 || darkContrast >= lightContrast
        ? dark
        : Colors.white;
  }
}
