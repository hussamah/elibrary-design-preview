import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_state.dart';
import 'screens/shell.dart';
import 'theme.dart';
import 'reader/reader_accent.dart';

void main() {
  runApp(const ELibraryPreviewApp());
}

class ELibraryPreviewApp extends StatefulWidget {
  const ELibraryPreviewApp({super.key});

  @override
  State<ELibraryPreviewApp> createState() => _ELibraryPreviewAppState();
}

class _ELibraryPreviewAppState extends State<ELibraryPreviewApp> {
  final AppState state = AppState();

  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ReaderAccent(
        controller: state.accent,
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            return MaterialApp(
              title: 'مكتبتي',
              debugShowCheckedModeBanner: false,
              locale: state.locale,
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: buildTheme(),
              home: const Shell(),
            );
          },
        ),
      ),
    );
  }
}
