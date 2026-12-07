import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/models/match_result.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/result_entry.dart';

void main() {
  testWidgets('Kratzer result dialog previews life changes and can reset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final players = [
      TournamentPlayer.generated(1),
      TournamentPlayer.generated(2),
      TournamentPlayer.generated(3),
    ];
    final match = GroupMatch(
      isKratzer: true,
      players: players,
      scratchEligiblePlayers: players,
      round: 1,
    );
    MatchResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await showDialog<MatchResult>(
                  context: context,
                  builder: (_) => KratzerResultDialog(
                    match: match,
                    currentLives: {players[0]: 0, players[1]: 1, players[2]: 3},
                    maximumLives: 3,
                    displayStyle: KratzerLifeDisplayStyle.hearts,
                  ),
                );
              },
              child: const Text('Ergebnis öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ergebnis öffnen'));
    await tester.pumpAndSettle();
    final eliminatedPlayerButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('kratzer-result-add-Teilnehmer 1')),
    );
    expect(eliminatedPlayerButton.onPressed, isNull);
    final addScratchButton = find.byKey(
      const ValueKey('kratzer-result-add-Teilnehmer 2'),
    );
    await tester.ensureVisible(addScratchButton);
    await tester.tap(addScratchButton);
    await tester.pumpAndSettle();
    expect(find.text('Game over'), findsNWidgets(2));
    await tester.tap(find.text('Zurücksetzen'));
    await tester.pumpAndSettle();
    expect(find.text('Game over'), findsOneWidget);
    await tester.tap(find.text('Kratzer speichern'));
    await tester.pumpAndSettle();

    expect(result?.kratzerLifeChanges, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
