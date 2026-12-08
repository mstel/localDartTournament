import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show TournamentFormatPlannerDialog;
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_format_planner.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';

void main() {
  const planner = TournamentFormatPlanner();
  TournamentPlanningRequest request(int? target, {int minimum = 1}) =>
      TournamentPlanningRequest(
        players: 12,
        boards: 3,
        minimumMatchesPerPlayer: minimum,
        minimumMinutes: 1,
        maximumMinutes: 2,
        targetMinutes: target,
        x01Selection: '501',
        checkoutType: 'double_out',
      );

  testWidgets('planner accepts any final format as the initial preference', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TournamentFormatPlannerDialog(initialPreferredFinalStage: null),
      ),
    );

    final preference = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(
        const ValueKey('planner-preferred-final-stage'),
        skipOffstage: false,
      ),
    );
    expect(preference.initialValue, isNull);
  });

  testWidgets('planner applies saved search defaults when opened', (
    tester,
  ) async {
    const defaults = TournamentPlanningSearchDefaults(
      enabledModes: {'single_knockout'},
      minimumDurationMinutes: 90,
      maximumDurationMinutes: 330,
      targetDurationMinutes: 210,
      requireGroupPhase: true,
      maximumStages: 4,
      preferredFinalStage: 'triple_knockout',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: TournamentFormatPlannerDialog(initialSearchDefaults: defaults),
      ),
    );

    expect(find.text('1 Std. 30 Min.'), findsOneWidget);
    expect(find.text('5 Std. 30 Min.'), findsOneWidget);
    expect(
      find.textContaining('3 Std. 30 Min. · Ähnliche Vorschläge'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Turnierformen'));
    await tester.tap(find.text('Turnierformen'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('planner-mode-single_knockout')),
          )
          .value,
      isTrue,
    );
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('planner-mode-kratzer')),
          )
          .value,
      isFalse,
    );
    await tester.ensureVisible(find.text('Aufbau & Gruppen'));
    await tester.tap(find.text('Aufbau & Gruppen'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('planner-require-groups')),
          )
          .value,
      isTrue,
    );
    final stages = tester.widget<DropdownButtonFormField<int>>(
      find.byType(DropdownButtonFormField<int>),
    );
    expect(stages.initialValue, 4);
    final finalStage = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('planner-preferred-final-stage')),
    );
    expect(finalStage.initialValue, 'triple_knockout');
  });

  testWidgets('planner offers a group final filter but not Kratzer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: TournamentFormatPlannerDialog()),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Aufbau & Gruppen'));
    await tester.tap(find.text('Aufbau & Gruppen'));
    await tester.pumpAndSettle();

    final preference = tester.widget<DropdownButton<String?>>(
      find.descendant(
        of: find.byKey(const ValueKey('planner-preferred-final-stage')),
        matching: find.byType(DropdownButton<String?>),
      ),
    );
    final options = preference.items!.map((item) => item.value).toList();
    expect(options, contains(null));
    expect(options, contains('groups'));
    expect(options, isNot(contains('kratzer')));
    expect(find.text('Egal - Alle Finalformen zulassen'), findsOneWidget);
  });

  testWidgets('Kratzer life setting is only shown when Kratzer is enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: TournamentFormatPlannerDialog()),
    );
    await tester.ensureVisible(find.text('Aufbau & Gruppen'));
    await tester.tap(find.text('Aufbau & Gruppen'));
    await tester.pumpAndSettle();
    expect(find.text('Maximale Leben im Kratzer-Modus'), findsNothing);

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pumpWidget(
      MaterialApp(
        home: TournamentFormatPlannerDialog(
          key: const ValueKey('kratzer-planner'),
          initialEnabledModes: const {'kratzer'},
        ),
      ),
    );
    await tester.ensureVisible(find.text('Aufbau & Gruppen'));
    await tester.tap(find.text('Aufbau & Gruppen'));
    await tester.pumpAndSettle();
    expect(find.text('Maximale Leben im Kratzer-Modus'), findsOneWidget);
  });

  testWidgets('seeding helper clarifies the last knockout phase scope', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TournamentFormatPlannerDialog(
          initialPreferredFinalStage: 'single_knockout',
        ),
      ),
    );
    await tester.ensureVisible(find.text('Aufbau & Gruppen'));
    await tester.tap(find.text('Aufbau & Gruppen'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Gilt nur für die gewünschte letzte Phase (KO-Phase), nicht für alle ausgewählten Phasen.',
      ),
      findsOneWidget,
    );
  });

  test('target replaces window and sorts by absolute distance', () {
    for (final target in [90, 180, 300]) {
      final results = planner.suggestFormats(request(target));
      expect(results, isNotEmpty);
      final distances = results
          .map((s) => (s.estimatedMinutes - target).abs())
          .toList();
      expect(distances, orderedEquals([...distances]..sort()));
      expect(results.every((s) => !s.isClosestAlternative), isTrue);
      expect(results.first.estimatedMinutes, greaterThan(2));
    }
  });

  test('target preserves minimum games when feasible', () {
    final results = planner.suggestFormats(request(180, minimum: 5));
    expect(results, isNotEmpty);
    expect(results.every((s) => s.minimumMatchesPerPlayer >= 5), isTrue);
  });

  test('window fallback is unchanged; invalid targets are rejected', () {
    expect(
      planner
          .suggestFormats(request(null))
          .every((s) => s.isClosestAlternative),
      isTrue,
    );
    expect(planner.suggestFormats(request(0)), isEmpty);
    expect(planner.suggestFormats(request(-1)), isEmpty);
  });

  testWidgets('planner pre-fills an adjusted tournament target duration', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TournamentFormatPlannerDialog(
          initialPlayerCount: 7,
          initialBoardCount: 3,
          initialTargetMinutes: 150,
        ),
      ),
    );

    expect(find.byKey(const ValueKey('planner-min-duration')), findsOneWidget);
    expect(find.byKey(const ValueKey('planner-max-duration')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('planner-target-duration')),
      findsOneWidget,
    );
    expect(find.textContaining('2 Std. 30 Min.'), findsOneWidget);
    expect(find.text('2 Std. 00 Min.'), findsOneWidget);
    expect(find.text('4 Std. 00 Min.'), findsOneWidget);
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].controller!.text, '7');
    expect(fields[1].controller!.text, '3');
    expect(tester.takeException(), isNull);
  });

  testWidgets('best/worst case keeps the configured target duration', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TournamentFormatPlannerDialog(
          initialPlayerCount: 7,
          initialTargetMinutes: 150,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('planner-best-worst-case')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('planner-best-worst-case')),
          )
          .value,
      isTrue,
    );
    expect(find.textContaining('2 Std. 30 Min.'), findsOneWidget);
    expect(find.textContaining('2 Std. 00 Min.'), findsOneWidget);
    expect(find.textContaining('4 Std. 00 Min.'), findsOneWidget);
    final targetButton = tester.widget<OutlinedButton>(
      find.descendant(
        of: find.byKey(const ValueKey('planner-target-duration')),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(targetButton.onPressed, isNull);
  });
}
