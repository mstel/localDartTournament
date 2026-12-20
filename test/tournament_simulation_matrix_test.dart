import 'package:flutter_test/flutter_test.dart';

import 'support/tournament_simulation_engine.dart';
import 'support/tournament_simulation_report_log.dart';
import 'support/tournament_simulation_scenarios.dart';

void main() {
  test('RHL production preset completes with home win, draw and away win', () {
    for (final homeWins in [10, 9, 8]) {
      final league = rhlDevelopmentScenario();
      for (var i = 0; i < league.games.length; i++) {
        league.games[i].score(i < homeWins ? 3 : 1, i < homeWins ? 1 : 3);
      }
      expect(league.complete, isTrue);
      expect(league.homePoints, homeWins);
      expect(league.awayPoints, 18 - homeWins);
      expect(league.games.length, 18);
    }
  });
  group('tournament simulation engine', () {
    test('completes common tournament option matrix', () {
      final engine = TournamentSimulationEngine();
      final reports = <TournamentSimulationReport>[];
      final failures = <String>[];
      for (final scenario in tournamentDevelopmentScenarios) {
        try {
          reports.add(engine.run(scenario));
        } catch (error) {
          failures.add('${scenario.name}: $error');
        }
      }
      writeTournamentSimulationLog(reports, failures: failures);

      for (var index = 0; index < reports.length; index++) {
        final report = reports[index];
        final scenario = tournamentDevelopmentScenarios.firstWhere(
          (s) => s.name == report.scenarioName,
        );
        final expectedFinalCount = scenario.stages.last.qualifiers;

        expect(
          report.finalPlayers,
          hasLength(expectedFinalCount),
          reason:
              '${report.scenarioName} muss $expectedFinalCount '
              'finale Teilnehmer ermitteln.',
        );
        expect(
          report.totalMatches,
          greaterThan(0),
          reason: '${report.scenarioName} muss Begegnungen erzeugen.',
        );
        for (final stage in report.stageReports) {
          expect(
            stage.outputCount,
            inInclusiveRange(1, stage.inputCount),
            reason: '${report.scenarioName} / ${stage.name}',
          );
        }
      }
      expect(
        failures,
        isEmpty,
        reason:
            'Produktive Laufzeit blockiert; Details im Turnier-Simulationslog.',
      );
    });

    test('double-KO reset final follows the configured final policy', () {
      TournamentSimulationScenario scenario(bool finalEndsTournament) =>
          TournamentSimulationScenario(
            name: 'Double-KO final ends: $finalEndsTournament',
            playerCount: 4,
            stages: [
              SimulationEliminationStageSpec(
                name: 'Double-KO',
                qualifiers: 1,
                lossLimit: 2,
                finalEndsTournament: finalEndsTournament,
              ),
            ],
          );

      final engine = TournamentSimulationEngine();
      int? resetSeed;
      for (var seed = 0; seed < 128; seed++) {
        final report = engine.run(
          scenario(false),
          seed: seed,
          randomResults: true,
        );
        if (report.stageReports.single.matches.any(
          (match) => match.label == 'Reset Final',
        )) {
          resetSeed = seed;
          break;
        }
      }
      expect(resetSeed, isNotNull);

      final resetReport = engine.run(
        scenario(false),
        seed: resetSeed!,
        randomResults: true,
      );
      final decisiveReport = engine.run(
        scenario(true),
        seed: resetSeed,
        randomResults: true,
      );
      expect(
        resetReport.stageReports.single.matches.any(
          (match) => match.label == 'Reset Final',
        ),
        isTrue,
      );
      expect(
        decisiveReport.stageReports.single.matches.any(
          (match) => match.label == 'Reset Final',
        ),
        isFalse,
      );
      expect(decisiveReport.finalPlayers, hasLength(1));
    });

    test('detects impossible qualifier requests', () {
      const scenario = TournamentSimulationScenario(
        name: 'ungueltige KO-Weiterkommen',
        playerCount: 4,
        stages: [
          SimulationEliminationStageSpec(
            name: 'K.-o.-Runde',
            qualifiers: 5,
            lossLimit: 1,
          ),
        ],
      );

      expect(
        () => TournamentSimulationEngine().run(scenario),
        throwsA(isA<TournamentSimulationFailure>()),
      );
    });

    test('rejects aggregate knockout slots over the phase cap', () {
      final scenario = TournamentSimulationScenario(
        name: 'Gruppen-KO-Slots über 500',
        playerCount: 289,
        stages: [
          SimulationGroupStageSpec(
            name: '17 Mini-KO-Gruppen',
            qualifiers: 17,
            groupSizes: List<int>.filled(17, 17),
            playTypes: List<String>.filled(17, 'mini_knockout'),
            fixedPerGroup: 1,
          ),
        ],
      );

      expect(
        () => TournamentSimulationEngine().run(scenario),
        throwsArgumentError,
      );
    });

    test('generated small-field phase combinations preserve qualifiers', () {
      final engine = TournamentSimulationEngine();
      final failures = <String>[];
      for (var playerCount = 2; playerCount <= 12; playerCount++) {
        final advancingCount = playerCount.clamp(2, 4);
        final scenarios = [
          TournamentSimulationScenario(
            name: 'generiert RR→KO mit $playerCount Teilnehmern',
            playerCount: playerCount,
            stages: [
              SimulationGroupStageSpec(
                name: 'Round Robin',
                qualifiers: advancingCount,
                groupSizes: [playerCount],
                fixedPerGroup: advancingCount,
              ),
              const SimulationEliminationStageSpec(
                name: 'Single-KO',
                qualifiers: 1,
                lossLimit: 1,
              ),
            ],
          ),
          TournamentSimulationScenario(
            name: 'generiert KO→Gruppe mit $playerCount Teilnehmern',
            playerCount: playerCount,
            stages: [
              SimulationEliminationStageSpec(
                name: 'KO-Vorrunde',
                qualifiers: advancingCount,
                lossLimit: 1,
              ),
              SimulationGroupStageSpec(
                name: 'Finalgruppe',
                qualifiers: 1,
                groupSizes: [advancingCount],
                playTypes: const ['round_robin'],
                fixedPerGroup: 1,
              ),
            ],
          ),
        ];
        if (playerCount >= 3) {
          scenarios.add(
            TournamentSimulationScenario(
              name: 'generiert Swiss→Double-KO mit $playerCount Teilnehmern',
              playerCount: playerCount,
              stages: [
                SimulationGroupStageSpec(
                  name: 'Swiss',
                  qualifiers: advancingCount,
                  groupSizes: [playerCount],
                  playTypes: const ['swiss'],
                  roundRobinRepeats: const [5],
                  fixedPerGroup: advancingCount,
                  swissFirstRoundMode: 'random',
                  swissFirstRoundSeed: 20261217 + playerCount,
                ),
                const SimulationEliminationStageSpec(
                  name: 'Double-KO',
                  qualifiers: 1,
                  lossLimit: 2,
                ),
              ],
            ),
          );
        }
        for (final scenario in scenarios) {
          try {
            final report = engine.run(
              scenario,
              seed: 20261217 + playerCount,
              randomResults: true,
            );
            expect(
              report.finalPlayers,
              hasLength(scenario.stages.last.qualifiers),
              reason: scenario.name,
            );
            for (final stage in report.stageReports) {
              for (final match in stage.matches) {
                if (!match.isKratzer) {
                  expect(match.homePlayer, isNot(match.awayPlayer));
                  expect(match.winner, isNotNull);
                }
              }
            }
          } catch (error) {
            failures.add('${scenario.name}: $error');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });
  });
}
