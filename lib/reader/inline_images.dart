import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'reader_accent.dart';

class InlineImage {
  const InlineImage(this.path, this.ar, this.en);
  final String path;
  final String ar;
  final String en;
}

const inlineImages = [
  InlineImage(
    'assets/images/landscape_meadow.jpg',
    'المرج والأرنب',
    'Meadow and rabbit',
  ),
  InlineImage(
    'assets/images/landscape_forest.jpg',
    'الغابة السحرية',
    'Magical forest',
  ),
  InlineImage(
    'assets/images/landscape_tea.jpg',
    'حديقة الشاي',
    'Garden tea party',
  ),
  InlineImage('assets/images/landscape_well.jpg', 'بئر الكتب', 'Well of books'),
];

class InlineLandscapeImage extends StatelessWidget {
  const InlineLandscapeImage({
    super.key,
    required this.index,
    required this.height,
    required this.onReplace,
    this.showControls = true,
  });
  final bool showControls;
  final int index;
  final double height;
  final VoidCallback onReplace;

  @override
  Widget build(BuildContext context) {
    final image = inlineImages[index];
    final ar = AppScope.of(context).isAr;
    final label = ar ? 'تبديل الصورة' : 'Replace image';
    return GestureDetector(
      onLongPress: onReplace,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                image.path,
                key: ValueKey(image.path),
                fit: BoxFit.cover,
                width: double.infinity,
                height: height,
                gaplessPlayback: false,
                semanticLabel: ar ? image.ar : image.en,
              ),
              Positioned(
                top: 6,
                right: 6,
                child: IgnorePointer(
                  ignoring: !showControls,
                  child: ExcludeSemantics(
                    excluding: !showControls,
                    child: AnimatedOpacity(
                      opacity: showControls ? 1 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: Tooltip(
                        message: label,
                        child: Semantics(
                          button: true,
                          label: label,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onReplace,
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.48),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.edit_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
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

Future<int?> showReplaceImageSheet(BuildContext context, int current) {
  final state = AppScope.of(context);
  final p = ReadPalette.of(state.readTheme);
  final ar = state.isAr;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * .82,
        ),
        decoration: BoxDecoration(
          color: p.chrome,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ar ? 'تبديل الصورة' : 'Replace image',
                    style: TextStyle(
                      color: p.chromeText,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: ar ? 'إغلاق' : 'Close',
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: Icon(Icons.close_rounded, color: p.chromeText),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                itemCount: inlineImages.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 132,
                ),
                itemBuilder: (_, i) {
                  final image = inlineImages[i];
                  final selected = i == current;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(sheetContext).pop(i),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? ReaderAccent.of(sheetContext)
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Image.asset(image.path, fit: BoxFit.cover),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ar ? image.ar : image.en,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.chromeText,
                            fontSize: 12.5,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
