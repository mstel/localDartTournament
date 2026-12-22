import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/data/app_database.dart';
import 'package:dart_tournament_manager/features/tournaments/data/tournament_storage.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/pages/tournament_results_page.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/run/final_ranking_tie_dialog.dart';
import 'package:dart_tournament_manager/features/tournaments/presentation/widgets/results/tournament_results_statistics.dart';
import 'package:dart_tournament_manager/features/rankings/domain/local_ranking.dart';
import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/shared/widgets/adaptive_content.dart';
import 'support/recorded_match.dart';

CreatedTournament resultsFixture({bool recorded = true}) {
  final match = recordedMatch();
  return CreatedTournament(
    name: 'Vereinsmeisterschaft',
    players: [match.homePlayer!, match.awayPlayer!],
    stages: [],
    runStages: [
      KnockoutTournamentRunStage(
        name: 'Finale',
        rounds: [
          [match],
        ],
      ),
    ],
  );
}

class ResultsStatisticsPreview extends StatelessWidget {
  const ResultsStatisticsPreview({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: AdaptiveContentList(
      children: [TournamentResultsStatistics(tournament: resultsFixture())],
    ),
  );
}

void main() {
  testWidgets(
    'manually resolves tied knockout end places and saves the order',
    (tester) async {
      final first = TournamentPlayer(name: 'Anna', isGenerated: true);
      final second = TournamentPlayer(name: 'Berta', isGenerated: true);
      final third = TournamentPlayer(name: 'Chris', isGenerated: true);
      final fourth = TournamentPlayer(name: 'Dora', isGenerated: true);
      GroupMatch result(
        TournamentPlayer winner,
        TournamentPlayer loser,
        int round,
      ) => GroupMatch(
        homePlayer: winner,
        awayPlayer: loser,
        round: round,
        homeLegs: 2,
        awayLegs: 0,
      );
      final tournament = CreatedTournament(
        name: 'Finale',
        players: [first, second, third, fourth],
        stages: const [
          TournamentStage(
            name: 'KO',
            type: 'single_knockout',
            knockoutParticipantCount: 4,
            generalTieResolutionMode: 'manual',
          ),
        ],
        runStages: [
          KnockoutTournamentRunStage(
            name: 'KO',
            rounds: [
              [result(first, second, 1), result(third, fourth, 1)],
              [result(first, third, 2)],
            ],
          ),
        ],
        completedStageIndexes: const {0},
        finishedAt: DateTime(2026, 1, 1, 12),
      );
      final koStage = tournament.runStages.single as KnockoutTournamentRunStage;
      FinalTieResolutionOutcome? outcome;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    outcome = await FinalRankingTieDialog.resolveBeforeFinish(
                      context: context,
                      tournament: tournament,
                      stageIndex: 0,
                      stage: koStage,
                    );
                  },
                  child: const Text('Abschließen'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abschließen'));
      await tester.pumpAndSettle();

      expect(
        find.text('Offener Gleichstand vor Turnierabschluss'),
        findsOneWidget,
      );
      await tester.tap(find.text('Manuell ordnen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nach unten').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Übernehmen'));
      await tester.pumpAndSettle();

      expect(outcome, FinalTieResolutionOutcome.proceedToFinish);
      expect(tournament.qualificationDecisionLog.last.resolvedOrder, [
        fourth.tournamentIdentity,
        second.tournamentIdentity,
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: TournamentResultsPage(
            tournament: tournament,
            database: _EmptyRankingDatabase(),
            storage: _MemoryResultStorage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Offene Gleichstände in der Endplatzierung'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('results statistics show zero and recorded best performances', (
    tester,
  ) async {
    final tournament = CreatedTournament.fromJson({
      ...resultsFixture().toJson(),
      'planningParameterSnapshot': const {
        'minutes501DoubleOut': 3.5,
        'boardIdleMinutes': 3.5,
      },
    });
    final stage = tournament.runStages.single as KnockoutTournamentRunStage;
    stage.matches.single.bestPerformances = const [
      BestPerformance(
        type: BestPerformanceType.score170,
        playerName: 'Anna Musterfrau',
        value: 170,
      ),
      BestPerformance(type: BestPerformanceType.bigFish170, playerName: 'Bert'),
      BestPerformance(
        type: BestPerformanceType.bullseyeFinish,
        playerName: 'Clara',
        details: 'Bullseye innen',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdaptiveContentList(
            children: [TournamentResultsStatistics(tournament: tournament)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bestleistungen'), findsOneWidget);
    expect(find.text('170 (Big Fish)'), findsOneWidget);
    expect(find.text('171+'), findsOneWidget);
    expect(find.text('180'), findsOneWidget);
    expect(find.text('Bullseye Finishes'), findsOneWidget);
    expect(find.text('High Finishes'), findsOneWidget);
    expect(find.text('Shortlegs'), findsOneWidget);
    final score170Card = find
        .ancestor(of: find.text('171+'), matching: find.byType(Card))
        .first;
    expect(
      find.descendant(of: score170Card, matching: find.text('1')),
      findsOneWidget,
    );
    expect(find.text('0'), findsNWidgets(3));
    expect(find.text('Anna Musterfrau · 171+'), findsOneWidget);
    expect(find.text('Bert · 170 (Big Fish)'), findsOneWidget);
    expect(find.text('Bullseye innen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'results keep statistics out of the overview and expose details',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TournamentResultsPage(
            tournament: resultsFixture(),
            database: _EmptyRankingDatabase(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Teilnehmerstatistiken'), findsNothing);
      expect(find.textContaining('Gewonnene / verlorene Legs'), findsNothing);
      final player = find.text('Anna Musterfrau').first;
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(player);
      await tester.pumpAndSettle();
      expect(find.text('Ergebnisse von Anna Musterfrau'), findsOneWidget);
      expect(find.text('1 Siege aus 1 gewerteten Begegnungen'), findsOneWidget);
      expect(find.byType(TournamentPlayerResultsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('expected duration shows the range around the estimate', (
    tester,
  ) async {
    final tournament =
        CreatedTournament.fromJson({
            ...resultsFixture().toJson(),
            'planningParameterSnapshot': const {
              'minutes501DoubleOut': 3.5,
              'boardIdleMinutes': 3.5,
            },
          })
          ..plannedMinimumMinutes = 184
          ..plannedMinutes = 220
          ..startedAt = DateTime(2026, 1, 1, 10)
          ..finishedAt = DateTime(2026, 1, 1, 12, 34)
          ..stages.add(
            const TournamentStage(
              name: 'Finale',
              type: 'single_knockout',
              gameFormat: TournamentGameFormat(bestOfLegs: 3),
              knockoutParticipantCount: 2,
            ),
          );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentResultsPage(
          tournament: tournament,
          database: _EmptyRankingDatabase(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final expectedRange = find.byKey(const ValueKey('expected-duration-range'));
    expect(find.text('Tatsächliche Turnierdauer: 2h 34m'), findsOneWidget);
    expect(
      find.text('Geschätzte Turnierdauer: 3h 40m (2h 56m–4h 24m)'),
      findsOneWidget,
    );
    expect(find.text('501 Double Out: 3,5 min/Leg'), findsOneWidget);
    expect(find.text('Board-Leerstand: 3,5 min je Wechsel'), findsOneWidget);
    expect(
      find.text('Zeitannahmen aus den Turniereinstellungen'),
      findsOneWidget,
    );
    final tooltipFinder = find.ancestor(
      of: expectedRange,
      matching: find.byType(Tooltip),
    );
    expect(
      tester.widget<Tooltip>(tooltipFinder.first).message,
      'Erwartete Spanne der Turnierdauer: '
      'Geschätzte Turnierdauer: 3h 40m (2h 56m–4h 24m)',
    );
    expect(find.textContaining('Ø '), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('completed results recommend timing values from measured play', (
    tester,
  ) async {
    final tournament = CreatedTournament.fromJson({
      ...resultsFixture().toJson(),
      'planningParameterSnapshot': const {
        'minutes501DoubleOut': 3.5,
        'boardIdleMinutes': 3.5,
      },
    });
    final stage = tournament.runStages.single as KnockoutTournamentRunStage;
    final start = DateTime(2026, 1, 1, 10);
    for (var index = 0; index < 4; index++) {
      final matchStart = start.add(Duration(minutes: index * 12));
      stage.rounds.first.add(
        GroupMatch(
          homePlayer: tournament.players.first,
          awayPlayer: tournament.players.last,
          round: 1,
          homeLegs: 2,
          awayLegs: 1,
          boardNumber: 1,
          startedAt: matchStart,
          finishedAt: matchStart.add(const Duration(minutes: 7)),
        ),
      );
    }
    tournament
      ..startedAt = start
      ..finishedAt = start.add(const Duration(hours: 1));
    tournament.stages.add(
      const TournamentStage(
        name: 'Finale',
        type: 'single_knockout',
        gameFormat: TournamentGameFormat(bestOfLegs: 3),
        knockoutParticipantCount: 2,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentResultsPage(
          tournament: tournament,
          database: _EmptyRankingDatabase(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Empfohlene Maßnahmen zur Zeitoptimierung'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining(
        'Gemessene Partiezeit von Aktivierung bis Ergebniseingabe (Summe): 28 min',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Mittlerer Abstand von Ergebniseingabe bis zur nächsten Aktivierung (enthält Lauf- und Eingabezeiten, kein physischer Board-Leerstand): 5 min',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        '501 Double Out: ca. 2,3 min/Leg statt 3,5 min einstellen',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Genauigkeit der Leg-Zeitannahmen: 66,7 %'),
      findsOneWidget,
    );
    expect(find.textContaining('Board-Leerstand: ca.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'manual results retain player stats without invented scorer highlights',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdaptiveContentList(
              children: [
                TournamentResultsStatistics(
                  tournament: resultsFixture(recorded: false),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('1 Siege · 0 Unentschieden · 0 Niederlagen'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Average: '), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final size in [
    const Size(360, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('results statistics at $size with 200 percent text', (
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
          home: TournamentResultsPage(
            tournament: resultsFixture(),
            database: _EmptyRankingDatabase(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 14; i++) {
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -450));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }
}

class _EmptyRankingDatabase extends LocalAppDatabase {
  @override
  Future<List<LocalRanking>> loadLocalRankings() async => const [];
}

class _MemoryResultStorage extends TournamentStorage {
  Map<String, dynamic>? savedTournament;

  @override
  Future<void> saveTournament(CreatedTournament tournament) async {
    savedTournament = tournament.toJson();
  }
}
