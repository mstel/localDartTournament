import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../tournament_workspace.dart';
import 'app_theme.dart';
import 'theme_controller.dart';
import '../features/backups/application/supabase_workspace_sync_service.dart';
import '../shared/widgets/arrow_key_dropdown_navigation.dart';

class DartTournamentApp extends StatefulWidget {
  const DartTournamentApp({super.key});

  @override
  State<DartTournamentApp> createState() => _DartTournamentAppState();
}

class _DartTournamentAppState extends State<DartTournamentApp> {
  final _workspaceSync = SupabaseWorkspaceSyncService.instance;

  @override
  void initState() {
    super.initState();
    _workspaceSync.start();
    AppThemeController.instance.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: AppThemeController.instance.themeModeNotifier,
    builder: (context, themeMode, _) => ValueListenableBuilder<AppThemeStyle>(
      valueListenable: AppThemeController.instance.themeStyleNotifier,
      builder: (context, style, _) {
        final christmas = style == AppThemeStyle.christmas;
        return MaterialApp(
          title: 'Dart Turnierverwaltung',
          locale: const Locale('de', 'DE'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('de', 'DE')],
          scrollBehavior: const DartTournamentScrollBehavior(),
          themeMode: themeMode,
          theme: buildDartTournamentTheme(christmas: christmas),
          darkTheme: buildDartTournamentDarkTheme(christmas: christmas),
          builder: (context, child) {
            final app = ArrowKeyDropdownNavigation(
              child: child ?? const SizedBox.shrink(),
            );
            return app;
          },
          home: const HomePage(),
        );
      },
    ),
  );
}

class DartTournamentScrollBehavior extends MaterialScrollBehavior {
  const DartTournamentScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}
