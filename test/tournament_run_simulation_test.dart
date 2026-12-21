import 'dart:convert';

import 'package:dart_tournament_manager/features/statistics/domain/best_performance.dart';
import 'package:dart_tournament_manager/features/tournaments/application/tournament_run_simulation.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show ProductionTournamentRuntime;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('random activation seeds differ from the previously selected seed', () {
    final first = TournamentRunSimulation.generateRandomSeed(differentFrom: 42);
    final second = TournamentRunSimulation.generateRandomSeed(
      differentFrom: first,
    );

    expect(first, isNot(42));
    expect(second, isNot(first));
  });

  CreatedTournament fixture({int boards = 1}) {
    final players = [
      for (var index = 1; index <= 4; index++)
        TournamentPlayer.generated(index),
    ];
    final matches = [
      GroupMatch(homePlayer: players[0], awayPlayer: players[1], round: 1),
      GroupMatch(homePlayer: players[2], awayPlayer: players[3], round: 1),
    ];
    return CreatedTournament(
      id: 'simulation-test',
      name: 'Simulationstest',
      players: players,
      boardCount: boards,
      stages: const [
        TournamentStage(
          name: 'Gruppenphase',
          type: 'groups',
          groupCount: 1,
          groupSizes: [4],
          groupPlayType: 'round_robin',
          qualifiedParticipantCount: 4,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppenphase',
          groupPlayType: 'round_robin',
          qualificationPlan: null,
          tieBreakers: const [],
          groups: [
            TournamentGroup(
              name: 'Gruppe A',
              playType: 'round_robin',
              players: players,
              matches: matches,
            ),
          ],
        ),
      ],
    );
  }

  TournamentRunSimulation simulation(
    CreatedTournament source,
    int seed, {
    TournamentPlanningParameters planningParameters =
        const TournamentPlanningParameters(),
    TournamentSimulationMode mode = TournamentSimulationMode.randomStep,
    int minimumMinutes = 1,
    int maximumMinutes = 5,
    bool autoStartMatches = true,
    bool stopAtStageBoundary = false,
    double dropoutProbabilityPercent = 0.5,
    TournamentSimulationDropoutMode dropoutMode =
        TournamentSimulationDropoutMode.loseOpen,
    double unexpectedEventProbabilityPercent = 1,
  }) => TournamentRunSimulation(
    source: source,
    planningParameters: planningParameters,
    seed: seed,
    mode: mode,
    minimumMinutes: minimumMinutes,
    maximumMinutes: maximumMinutes,
    dropoutProbabilityPercent: dropoutProbabilityPercent,
    dropoutMode: dropoutMode,
    unexpectedEventProbabilityPercent: unexpectedEventProbabilityPercent,
    autoStartMatches: autoStartMatches,
    runtimeFactory: ProductionTournamentRuntime.new,
    stopAtStageBoundary: stopAtStageBoundary,
  );

  test('simulation can stop with one completed phase ready to adopt', () {
    final run = simulation(fixture(boards: 2), 42, stopAtStageBoundary: true);

    var steps = 0;
    while (!run.isStageComplete && steps++ < 10) {
      expect(run.nextStep(), isTrue);
    }

    expect(run.isStageComplete, isTrue);
    expect(run.isComplete, isFalse);
    expect(run.tournament.activeStageIndex, 0);
    final matches = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches;
    expect(
      matches,
      everyElement(predicate<GroupMatch>((match) => match.hasResult)),
    );
  });

  test(
    'simulated disqualification uses production withdrawal results and undo',
    () {
      final source = fixture();
      final group =
          (source.runStages.single as GroupTournamentRunStage).groups.single;
      group.matches
        ..clear()
        ..addAll([
          for (var home = 0; home < group.players.length; home++)
            for (var away = home + 1; away < group.players.length; away++)
              GroupMatch(
                homePlayer: group.players[home],
                awayPlayer: group.players[away],
                round: 1,
              ),
        ]);
      final run = simulation(
        source,
        42,
        dropoutProbabilityPercent: 100,
        dropoutMode: TournamentSimulationDropoutMode.disqualified,
        stopAtStageBoundary: true,
      );

      expect(run.nextStep(), isTrue);
      expect(run.tournament.withdrawals, hasLength(1));
      expect(run.tournament.withdrawals.single.isDisqualified, isTrue);
      final simulatedGroup =
          (run.tournament.runStages.single as GroupTournamentRunStage)
              .groups
              .single;
      expect(
        simulatedGroup.matches.where(
          (match) => match.matchOutcome == MatchOutcome.disqualified,
        ),
        isNotEmpty,
      );
      final afterStep = jsonEncode(run.tournament.toJson());

      expect(run.undoLastStep(), isTrue);
      expect(run.tournament.withdrawals, isEmpty);
      expect(run.nextStep(), isTrue);
      expect(jsonEncode(run.tournament.toJson()), afterStep);
    },
  );

  test('simulating a whole phase is undoable as one operation', () async {
    final run = simulation(
      fixture(boards: 2),
      42,
      autoStartMatches: false,
      stopAtStageBoundary: true,
    );

    final steps = await run.simulateCurrentStage();

    expect(steps, greaterThan(0));
    expect(run.autoStartMatches, isFalse);
    expect(run.isStageComplete, isTrue);
    expect(run.stepCount, 2);
    expect(run.undoLastStep(), isTrue);
    expect(run.isStageComplete, isFalse);
    expect(run.stepCount, 0);
    expect(run.elapsed, Duration.zero);
  });

  test(
    'random boards advance independently and undo restores the full state',
    () {
      final source = fixture(boards: 2);
      final sourceJson = jsonEncode(source.toJson());
      final run = simulation(source, 42);

      expect(run.nextStep(), isTrue);
      final firstStep = jsonEncode(run.tournament.toJson());
      final matches =
          (run.tournament.runStages.single as GroupTournamentRunStage)
              .groups
              .single
              .matches;
      expect(matches.where((match) => match.hasResult), hasLength(1));
      expect(matches.where((match) => match.startedAt != null), hasLength(2));
      expect(run.elapsed.inMinutes, greaterThan(0));
      expect(jsonEncode(source.toJson()), sourceJson);

      expect(run.undoLastStep(), isTrue);
      expect(run.elapsed, Duration.zero);
      final restored =
          (run.tournament.runStages.single as GroupTournamentRunStage)
              .groups
              .single
              .matches;
      expect(
        restored,
        everyElement(
          predicate<GroupMatch>(
            (match) =>
                !match.hasResult &&
                match.startedAt == null &&
                match.finishedAt == null &&
                match.boardNumber == null,
          ),
        ),
      );
      expect(run.nextStep(), isTrue);
      expect(jsonEncode(run.tournament.toJson()), firstStep);
    },
  );

  test('fixed matches honor the configured board idle time', () {
    final source = fixture();
    final parameters = TournamentPlanningParameters.fromValues({
      PlanningParameter.minutes501DoubleOut: 1,
      PlanningParameter.boardIdleMinutes: 2,
    });
    final run = simulation(
      source,
      42,
      planningParameters: parameters,
      mode: TournamentSimulationMode.fixedStep,
    );

    expect(run.nextStep(), isTrue);
    final matches = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches;
    final finished = matches.singleWhere((match) => match.hasResult);
    final running = matches.singleWhere(
      (match) => !match.hasResult && match.startedAt != null,
    );

    expect(
      running.startedAt!.difference(finished.finishedAt!),
      Duration(seconds: (parameters.boardIdleMinutes * 60).round()),
    );
    expect(source.runStages.single, isA<GroupTournamentRunStage>());
    expect(
      (source.runStages.single as GroupTournamentRunStage)
          .groups
          .single
          .matches,
      everyElement(
        predicate<GroupMatch>(
          (match) => !match.hasResult && match.startedAt == null,
        ),
      ),
    );
  });

  test('manual starts can use a board during its scheduled idle time', () {
    final parameters = TournamentPlanningParameters.fromValues({
      PlanningParameter.minutes501DoubleOut: 1,
      PlanningParameter.boardIdleMinutes: 2,
    });
    final run = simulation(
      fixture(),
      42,
      planningParameters: parameters,
      mode: TournamentSimulationMode.fixedStep,
    )..setAutoStartMatches(false);
    final match = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches
        .first;

    expect(run.startMatch(match, 1), isTrue);
    expect(run.nextStep(), isTrue);

    final nextMatch =
        (run.tournament.runStages.single as GroupTournamentRunStage)
            .groups
            .single
            .matches
            .firstWhere((candidate) => !candidate.isResolved);
    expect(run.availableBoardsFor(nextMatch), contains(match.boardNumber));
    expect(run.startMatch(nextMatch, match.boardNumber!), isTrue);
  });

  test('random durations include seeded seconds within minute bounds', () {
    final run = simulation(
      fixture(),
      42,
      minimumMinutes: 4,
      maximumMinutes: 15,
    );
    final match = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches
        .first;

    expect(run.startMatch(match, 1), isTrue);
    expect(run.nextStep(), isTrue);

    final completed =
        (run.tournament.runStages.single as GroupTournamentRunStage)
            .groups
            .single
            .matches
            .singleWhere((match) => match.hasResult);
    final duration = completed.finishedAt!.difference(completed.startedAt!);
    expect(duration.inSeconds, inInclusiveRange(240, 900));
    expect(duration.inSeconds % 60, isNot(0));
  });

  test('a free board can start another match while other boards stay busy', () {
    final players = [
      for (var index = 1; index <= 8; index++)
        TournamentPlayer.generated(index),
    ];
    final matches = [
      for (var home = 0; home < players.length; home++)
        for (var away = home + 1; away < players.length; away++)
          GroupMatch(
            homePlayer: players[home],
            awayPlayer: players[away],
            round: 1,
          ),
    ];
    final tournament = CreatedTournament(
      id: 'simulation-availability-test',
      name: 'Simulation Verfügbarkeit',
      players: players,
      boardCount: 4,
      stages: const [
        TournamentStage(
          name: 'Gruppenphase',
          type: 'groups',
          groupCount: 1,
          groupSizes: [8],
          groupPlayType: 'round_robin',
          qualifiedParticipantCount: 8,
        ),
      ],
      runStages: [
        GroupTournamentRunStage(
          name: 'Gruppenphase',
          groupPlayType: 'round_robin',
          qualificationPlan: null,
          tieBreakers: const [],
          groups: [
            TournamentGroup(
              name: 'Gruppe A',
              playType: 'round_robin',
              players: players,
              matches: matches,
            ),
          ],
        ),
      ],
    );
    final run = simulation(tournament, 42)..setAutoStartMatches(false);
    final simulatedMatches =
        (run.tournament.runStages.single as GroupTournamentRunStage)
            .groups
            .single
            .matches;

    expect(run.startMatch(simulatedMatches.first, 1), isTrue);
    expect(run.startMatch(simulatedMatches[13], 2), isTrue);
    expect(run.nextStep(), isTrue);

    final running = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches
        .where((match) => match.startedAt != null && !match.isResolved);
    expect(running, hasLength(1));
    final availableBoards = run.availableBoardsFor(simulatedMatches[22]);
    expect(availableBoards, isNotEmpty);
    expect(run.startMatch(simulatedMatches[22], availableBoards.first), isTrue);
    expect(
      (run.tournament.runStages.single as GroupTournamentRunStage)
          .groups
          .single
          .matches
          .where((match) => match.startedAt != null && !match.isResolved),
      hasLength(2),
    );
  });

  test('manual starts work without automatic starts and are undoable', () {
    final source = fixture(boards: 2);
    final sourceJson = jsonEncode(source.toJson());
    final run = simulation(source, 42)..setAutoStartMatches(false);
    final matches = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches;

    expect(run.autoStartMatches, isFalse);
    expect(run.nextStep(), isFalse);
    expect(
      matches,
      everyElement(predicate<GroupMatch>((m) => m.startedAt == null)),
    );
    expect(run.availableBoardsFor(matches[1]), contains(1));
    expect(run.startMatch(matches[1], 1), isTrue);
    expect(matches[1].startedAt, isNotNull);
    expect(matches[0].startedAt, isNull);
    expect(jsonEncode(source.toJson()), sourceJson);
    expect(run.eventLog.last, contains('manuell gestartet'));

    expect(run.undoLastStep(), isTrue);
    final restoredMatches =
        (run.tournament.runStages.single as GroupTournamentRunStage)
            .groups
            .single
            .matches;
    expect(restoredMatches[1].startedAt, isNull);
    expect(run.eventLog.last, contains('rückgängig gemacht'));
  });

  test('reset restores the beginning while preserving simulation options', () {
    final run = simulation(fixture(), 42)..setAutoStartMatches(false);
    expect(run.nextStep(), isFalse);
    final match = (run.tournament.runStages.single as GroupTournamentRunStage)
        .groups
        .single
        .matches
        .first;
    expect(run.startMatch(match, 1), isTrue);
    run.reset();

    expect(run.elapsed, Duration.zero);
    expect(run.stepCount, 0);
    expect(run.autoStartMatches, isFalse);
    expect(run.canUndo, isFalse);
    expect(run.eventLog.last, contains('zurückgesetzt'));
    expect(
      (run.tournament.runStages.single as GroupTournamentRunStage)
          .groups
          .single
          .matches,
      everyElement(predicate<GroupMatch>((m) => m.startedAt == null)),
    );
  });

  test('reset can establish a new seed as the next reproducible baseline', () {
    final run = simulation(fixture(), 42);
    final seed = TournamentRunSimulation.generateRandomSeed(
      differentFrom: run.seed,
    );

    run.reset(seed: seed);
    expect(run.seed, seed);
    expect(run.stepCount, 0);
    expect(run.canUndo, isFalse);
    expect(run.nextStep(), isTrue);
    run.reset();

    expect(run.seed, seed);
    expect(run.stepCount, 0);
    expect(run.canUndo, isFalse);
  });

  test(
    'unexpected simulation events are seeded, configurable and undoable',
    () {
      final events = <String>{};
      for (var seed = 1; seed <= 120; seed++) {
        final run = simulation(
          fixture(),
          seed,
          dropoutProbabilityPercent: 0,
          unexpectedEventProbabilityPercent: 100,
        );
        expect(run.nextStep(), isTrue);
        events.addAll(
          run.eventLog.where(
            (line) => line.contains('Unvorhergesehenes Ereignis'),
          ),
        );
        final firstState = jsonEncode(run.tournament.toJson());
        final firstUnexpectedEvents = run.eventLog
            .where((line) => line.contains('Unvorhergesehenes Ereignis'))
            .toList();
        expect(run.undoLastStep(), isTrue);
        expect(run.nextStep(), isTrue);
        expect(jsonEncode(run.tournament.toJson()), firstState);
        expect(
          run.eventLog.where(
            (line) => line.contains('Unvorhergesehenes Ereignis'),
          ),
          firstUnexpectedEvents,
        );
      }

      expect(
        events.any((line) => line.contains('Ergebnis korrigiert')),
        isTrue,
      );
      expect(
        events.any((line) => line.contains('Ergebnis zurückgesetzt')),
        isTrue,
      );
      expect(events.any((line) => line.contains('Partie vorgezogen')), isTrue);
      expect(events.any((line) => line.contains('Bestleistung 180')), isTrue);
    },
  );

  test('adopting simulation results keeps only actual best performances', () {
    final source = fixture();
    const actualPerformance = BestPerformance(
      type: BestPerformanceType.score180,
      playerName: 'Teilnehmer 1',
      participantId: 'generated-1',
      value: 180,
    );
    final sourceStage = source.runStages.single as GroupTournamentRunStage;
    sourceStage.groups.single.matches.first.bestPerformances = const [
      actualPerformance,
    ];

    TournamentRunSimulation? simulationWithSyntheticPerformance;
    for (var seed = 1; seed <= 120; seed++) {
      final run = simulation(
        source,
        seed,
        dropoutProbabilityPercent: 0,
        unexpectedEventProbabilityPercent: 100,
      );
      for (var step = 0; step < 8; step++) {
        final hasSynthetic = run.tournament.runStages
            .expand(
              (stage) => stage is GroupTournamentRunStage
                  ? stage.groups.expand((group) => group.matches)
                  : const <GroupMatch>[],
            )
            .any(
              (match) => match.bestPerformances.any(
                (performance) =>
                    performance.details == 'Simuliert nachgetragen',
              ),
            );
        if (hasSynthetic) {
          simulationWithSyntheticPerformance = run;
          break;
        }
        if (!run.nextStep()) break;
      }
      if (simulationWithSyntheticPerformance != null) break;
    }

    expect(simulationWithSyntheticPerformance, isNotNull);
    final adopted =
        simulationWithSyntheticPerformance!.stageForAdoption(0)
            as GroupTournamentRunStage;
    final performances = adopted.groups
        .expand((group) => group.matches)
        .expand((match) => match.bestPerformances)
        .toList();
    expect(
      performances.map((performance) => jsonEncode(performance.toJson())),
      contains(jsonEncode(actualPerformance.toJson())),
    );
    expect(
      performances.any(
        (performance) => performance.details == 'Simuliert nachgetragen',
      ),
      isFalse,
    );
  });

  test('zero unexpected event probability suppresses injected events', () {
    final run = simulation(
      fixture(),
      42,
      dropoutProbabilityPercent: 0,
      unexpectedEventProbabilityPercent: 0,
    );

    expect(run.nextStep(), isTrue);
    expect(
      run.eventLog.any((line) => line.contains('Unvorhergesehenes Ereignis')),
      isFalse,
    );
    expect(run.unexpectedEventProbabilityPercent, 0);
  });
}
