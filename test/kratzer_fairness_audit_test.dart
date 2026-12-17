import 'dart:convert';

import 'package:dart_tournament_manager/features/tournaments/domain/engines/kratzer_fairness_audit.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/kratzer_fairness_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'fairness report measures games, rests, repeats, and wait without writes',
    () {
      final players = [
        for (final name in ['Anna', 'Berta', 'Clara'])
          TournamentPlayer.create(name: name, isGenerated: false),
      ];
      GroupMatch completed(
        int round,
        List<int> indexes,
        int scratchIndex,
        int startMinute,
        int finishMinute,
      ) => GroupMatch(
        isKratzer: true,
        players: [for (final index in indexes) players[index]],
        scratchEligiblePlayers: [for (final index in indexes) players[index]],
        scratchedPlayer: players[scratchIndex],
        round: round,
        startedAt: DateTime.utc(2026, 12, 1, 9, startMinute),
        finishedAt: DateTime.utc(2026, 12, 1, 9, finishMinute),
      );
      final matches = [
        completed(1, [0, 1, 2], 0, 0, 10),
        completed(2, [0, 2], 2, 20, 30),
        completed(3, [1, 2], 1, 45, 55),
      ];
      final before = jsonEncode(
        matches.map((match) => match.toJson()).toList(),
      );

      final report = const KratzerFairnessAudit().evaluate(
        participants: players,
        matches: matches,
      );
      final byName = {
        for (final player in report.players) player.player.name: player,
      };

      expect(report.completedMatches, 3);
      expect(report.repeatedEncounters, 2);
      expect(report.averageGamesPerPlayer, closeTo(7 / 3, 0.0001));
      expect(byName['Anna']!.gamesPlayed, 2);
      expect(byName['Berta']!.roundsSatOut, 1);
      expect(byName['Clara']!.gamesPlayed, 3);
      expect(byName['Clara']!.repeatEncounters, 2);
      expect(byName['Anna']!.averageWait, const Duration(minutes: 10));
      expect(
        jsonEncode(matches.map((match) => match.toJson()).toList()),
        before,
      );
      expect(report.toJson()['players'], hasLength(3));
    },
  );

  testWidgets('fairness summary wraps at mobile, tablet, and desktop widths', (
    tester,
  ) async {
    final player = TournamentPlayer.create(
      name: 'Langer Teilnehmername für die Fairnessanzeige',
      isGenerated: false,
    );
    final report = KratzerFairnessReport(
      players: [
        KratzerPlayerFairnessReport(
          player: player,
          gamesPlayed: 4,
          roundsSatOut: 2,
          repeatEncounters: 1,
          averageWait: const Duration(minutes: 12),
          gamesFromAverage: -0.5,
        ),
      ],
      completedMatches: 4,
      repeatedEncounters: 1,
      averageGamesPerPlayer: 4.5,
    );

    for (final size in [
      const Size(360, 800),
      const Size(800, 600),
      const Size(1440, 900),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(2),
            ),
            child: Scaffold(
              body: ListView(
                children: [
                  KratzerFairnessSummary(
                    key: ValueKey(size.width),
                    report: report,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Fairness-Auswertung'));
      await tester.pumpAndSettle();
      expect(find.text(player.name), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.reset);
  });
}
