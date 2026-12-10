import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/creation/stage_setup_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses the requested new-tournament tie-breaker defaults', () {
    expect(defaultGroupTieBreakers, [
      'points',
      'legDifference',
      'legsFor',
      'headToHead',
      'medianBuchholz',
      'elo',
    ]);
    expect(defaultGroupTieBreakers, isNot(contains('buchholz')));
    expect(defaultSwissTieBreakers.last, 'elo');
  });

  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('explains each tie-breaker at $size and large text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: GroupTieBreakerSetup(
                tieBreakers: defaultGroupTieBreakers,
                onMoveTieBreaker: (_, _) async {},
                onAddTieBreaker: (_) async {},
                onRemoveTieBreaker: (_) async {},
              ),
            ),
          ),
        ),
      );

      final tooltips = find.ancestor(
        of: find.byIcon(Icons.info_outline),
        matching: find.byType(Tooltip),
      );
      expect(tooltips, findsNWidgets(defaultGroupTieBreakers.length));
      final messages = tooltips
          .evaluate()
          .map((element) => (element.widget as Tooltip).message)
          .toList();
      expect(messages, hasLength(defaultGroupTieBreakers.length));
      expect(messages[0], contains('Matchpunkte'));
      expect(
        messages[0],
        contains('Sieg = 3 Punkte, Unentschieden = 1 Punkt, Niederlage = 0'),
      );
      expect(messages[0], contains('nicht die Anzahl einzelner Legs'));
      expect(messages[1], contains('Leg-Differenz'));
      expect(messages[2], contains('Gewonnene Legs'));
      expect(messages[3], contains('Direkter Vergleich'));
      expect(messages[3], contains('Matchpunkte aus den direkten Duellen'));
      expect(messages[4], contains('Median-Buchholz'));
      expect(messages[5], contains('Elo'));
      expect(find.text('Matchpunkte'), findsOneWidget);
      expect(
        tester.getSize(tooltips.first).shortestSide,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('adds and removes Swiss tie-breakers', (tester) async {
    String? added;
    String? removed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupTieBreakerSetup(
            tieBreakers: const ['points', 'medianBuchholz'],
            swiss: true,
            onMoveTieBreaker: (_, _) async {},
            onAddTieBreaker: (tieBreaker) async => added = tieBreaker,
            onRemoveTieBreaker: (tieBreaker) async => removed = tieBreaker,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Tie-Breaker hinzufügen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buchholz').last);
    await tester.pumpAndSettle();
    expect(added, 'buchholz');

    await tester.tap(
      find.byKey(const ValueKey('group-tie-breaker-remove-medianBuchholz')),
    );
    await tester.pumpAndSettle();
    expect(removed, 'medianBuchholz');
    expect(tester.takeException(), isNull);
  });
}
