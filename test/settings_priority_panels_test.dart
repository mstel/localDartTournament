import 'package:dart_tournament_manager/features/settings/presentation/priority_notice_settings_panel.dart';
import 'package:dart_tournament_manager/features/settings/presentation/tie_breaker_defaults_panel.dart';
import 'package:dart_tournament_manager/features/settings/presentation/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('global settings no longer contain tournament hint settings', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.tap(find.byType(ChoiceChip).at(3));
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.text('Sonstige Einstellungen'), findsNothing);
    expect(find.text('Standardwerte'), findsNWidgets(2));
    expect(find.text('PDF-Spielplan Einstellungen'), findsOneWidget);
    expect(find.text('Auslosungsrad'), findsNothing);
    expect(find.text('Tools'), findsNothing);

    await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Tie Breaker Standardwerte'),
      200,
    );
    await tester.tap(find.text('Tie Breaker Standardwerte'));
    await tester.pumpAndSettle();
    expect(find.text('Tie Breaker Standardwerte'), findsOneWidget);
    expect(find.textContaining('Alle verfügbaren Kriterien'), findsOneWidget);
    expect(find.text('Gruppenphasen'), findsOneWidget);
    expect(find.text('Swiss-Phasen'), findsOneWidget);
    expect(find.byTooltip('Tie-Breaker hinzufügen'), findsNothing);
    expect(find.byIcon(Icons.remove_circle_outline), findsNothing);

    expect(find.text('Ton Modus Einstellungen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global settings do not expose the tools section', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(find.text('Tools'), findsNothing);
    expect(find.text('Auslosungsrad'), findsNothing);
    expect(find.text('Team Game'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('hint settings fit $size with large text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(child: PriorityNoticeSettingsPanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hinweiseinstellungen'), findsOneWidget);
      await tester.tap(find.text('Hinweiseinstellungen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Prioritätshinweis pro Teilnehmer ab Verzug von'),
        findsOneWidget,
      );
      expect(
        find.text('Prioritätshinweis pro Gruppe ab Verzug von'),
        findsOneWidget,
      );
      expect(find.text('Prozentuale Berechnung verwenden'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tie-breaker defaults fit $size with large text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(child: TieBreakerDefaultsPanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tie Breaker Standardwerte'), findsOneWidget);
      await tester.tap(find.text('Tie Breaker Standardwerte'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Alle verfügbaren Kriterien'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
