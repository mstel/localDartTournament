import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/stage_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('live tournament navigation omits the statistics tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StageViewModeSwitch(
            selectedMode: StageViewMode.dashboard,
            onModeChanged: _ignoreMode,
          ),
        ),
      ),
    );

    expect(find.text('Statistik'), findsNothing);
    expect(find.text('Übersicht'), findsOneWidget);
    expect(find.text('Partien & Ergebnisse'), findsOneWidget);
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(find.text('Leitung'), findsNothing);
  });

  testWidgets(
    'director navigation appears only when director mode is enabled',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StageViewModeSwitch(
              selectedMode: StageViewMode.director,
              onModeChanged: _ignoreMode,
              directorModeEnabled: true,
            ),
          ),
        ),
      );

      expect(find.text('Leitung'), findsOneWidget);
    },
  );

  testWidgets('stage action menu exposes phase controls', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TournamentStageActionsMenu(
            onUndoLastMatch: () {},
            canUndoLastMatch: true,
            onResetStage: () {},
            canResetStage: true,
            onFinishStageEarly: () {},
            canFinishStageEarly: true,
            onCompleteStage: () {},
            canCompleteStage: true,
            onPreviewNextStage: () {},
          ),
        ),
      ),
    );

    final menu = find.byKey(const ValueKey('tournament-stage-actions-menu'));
    expect(
      find.descendant(of: menu, matching: find.byIcon(Icons.tune)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: menu, matching: find.byIcon(Icons.expand_more)),
      findsOneWidget,
    );
    final buttonSurface = tester.widget<Container>(
      find.descendant(of: menu, matching: find.byType(Container)).first,
    );
    expect((buttonSurface.decoration! as BoxDecoration).color, isNotNull);

    await tester.tap(menu);
    await tester.pumpAndSettle();

    expect(find.text('Letzte Partie rückgängig'), findsOneWidget);
    expect(find.text('Phase zurücksetzen'), findsOneWidget);
    expect(find.text('Phase vorzeitig beenden'), findsOneWidget);
    expect(find.text('Phase abschließen'), findsOneWidget);
    expect(find.text('Vorschau nächste Phase'), findsOneWidget);
  });
}

void _ignoreMode(StageViewMode _) {}
