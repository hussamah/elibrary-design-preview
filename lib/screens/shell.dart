import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import 'library_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 1;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    return Scaffold(
      backgroundColor: T.navy,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: switch (_tab) {
                1 => const LibraryScreen(key: ValueKey('lib')),
                0 => _HomeTab(key: const ValueKey('home'), onOpenLibrary: () => setState(() => _tab = 1)),
                4 => const _MoreTab(key: ValueKey('more')),
                3 => _SimpleTab(key: const ValueKey('stats'), title: s.stats, icon: Icons.insights_rounded),
                _ => _SimpleTab(key: const ValueKey('add'), title: s.add, icon: Icons.add_circle_outline_rounded),
              },
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 10,
            left: 0,
            right: 0,
            child: Center(
              child: _TopNav(
                index: _tab,
                labels: [s.home, s.library, s.add, s.stats, s.more],
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopNav extends StatelessWidget {
  const _TopNav({required this.index, required this.labels, required this.onChanged});
  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(5),
          constraints: BoxConstraints(maxWidth: w - 24),
          decoration: BoxDecoration(
            color: const Color(0xFF16202C).withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 6))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < labels.length; i++)
                Flexible(
                  child: Semantics(
                    button: true,
                    selected: index == i,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        height: 40,
                        constraints: const BoxConstraints(minWidth: 52),
                        padding: EdgeInsets.symmetric(horizontal: w < 380 ? 9 : 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          color: index == i ? const Color(0xFF2B3949) : Colors.transparent,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labels[i],
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: index == i ? FontWeight.w800 : FontWeight.w600,
                              color: index == i ? T.sky : const Color(0xFFD5DCE4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({super.key, required this.onOpenLibrary});
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final reading = state.books.where((b) => b.status == BookStatus.reading).toList();
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(center: Alignment(0, -0.6), radius: 1.3, colors: [Color(0xFF122033), T.navy, T.navyDeep]),
      ),
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 84, 20, 40),
        children: [
          Text(s.homeGreeting, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: T.textOnNavy)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(colors: [Color(0xFF1B3A5A), Color(0xFF12263B)]),
              border: Border.all(color: T.navyLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.dailyGoal, style: const TextStyle(color: T.mutedOnNavy, fontSize: 13)),
                const SizedBox(height: 6),
                Text('18 / 30 ${s.minutes}', style: const TextStyle(color: T.textOnNavy, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: 0.6,
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    color: T.amber,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(s.continueReading, style: const TextStyle(color: T.textOnNavy, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          for (final b in reading)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: T.navyCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: T.navyLine),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_stories_rounded, color: T.sky),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(b.title,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: T.textOnNavy, fontFamily: T.bookFont, fontSize: 16)),
                  ),
                  Text('${(b.progress * 100).round()}%', style: const TextStyle(color: T.mutedOnNavy)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SimpleTab extends StatelessWidget {
  const _SimpleTab({super.key, required this.title, required this.icon});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final s = S.of(AppScope.of(context));
    return Container(
      color: T.navy,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: T.sky),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(color: T.textOnNavy, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(s.comingSoon, textAlign: TextAlign.center, style: const TextStyle(color: T.mutedOnNavy)),
        ],
      ),
    );
  }
}

class _MoreTab extends StatelessWidget {
  const _MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(state);
    final items = [
      (Icons.spellcheck_rounded, s.vocab),
      (Icons.shelves, s.shelves),
      (Icons.download_rounded, s.offline),
      (Icons.settings_rounded, s.settings),
    ];
    return Container(
      color: T.navy,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 84, 20, 40),
        children: [
          Text(s.more, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: T.textOnNavy)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: T.navyCard, borderRadius: BorderRadius.circular(18), border: Border.all(color: T.navyLine)),
            child: Row(
              children: [
                const Icon(Icons.language_rounded, color: T.sky),
                const SizedBox(width: 12),
                Expanded(child: Text(s.language, style: const TextStyle(color: T.textOnNavy, fontWeight: FontWeight.w700))),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('عربي')),
                    ButtonSegment(value: false, label: Text('EN')),
                  ],
                  selected: {state.isAr},
                  onSelectionChanged: (v) {
                    if (v.first != state.isAr) state.toggleLocale();
                  },
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: T.sky,
                    selectedForegroundColor: const Color(0xFF062033),
                    foregroundColor: T.textOnNavy,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final it in items)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: T.navyCard, borderRadius: BorderRadius.circular(18), border: Border.all(color: T.navyLine)),
              child: Row(
                children: [
                  Icon(it.$1, color: T.sky),
                  const SizedBox(width: 12),
                  Expanded(child: Text(it.$2, style: const TextStyle(color: T.textOnNavy, fontWeight: FontWeight.w700))),
                  const Icon(Icons.chevron_right_rounded, color: T.mutedOnNavy),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
