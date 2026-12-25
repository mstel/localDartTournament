import 'package:flutter_test/flutter_test.dart';
import 'package:dart_tournament_manager/features/tournaments/application/expanded_format_planner.dart';
import 'package:dart_tournament_manager/features/tournaments/application/configuration_duration_estimator.dart';
import 'package:dart_tournament_manager/features/tournaments/application/format_quality_evaluator.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_format_planner.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_planning_parameters.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/planning_format_progression.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';

void main() {
  test(
    'target ranking and optional sets/draws preserve all search constraints',
    () async {
      final results = await const ExpandedFormatPlanner().suggest(
        const TournamentPlanningRequest(
          players: 12,
          boards: 4,
          minimumMatchesPerPlayer: 2,
          minimumMinutes: 0,
          maximumMinutes: 1,
          targetMinutes: 240,
          x01Selection: 'variable_301_501',
          checkoutType: 'double_out',
          maximumGroups: 2,
          maximumStages: 4,
          maximumLives: 5,
          requireGroupPhase: true,
          allowDraws: true,
          allowSets: true,
        ),
      );
      expect(results, isNotEmpty);
      final distances = results
          .map((s) => (s.estimatedMinutes - 240).abs())
          .toList();
      expect(distances, [...distances]..sort());
      for (final result in results) {
        expect(result.minimumMatchesPerPlayer, greaterThanOrEqualTo(2));
        expect(result.configurations.length, lessThanOrEqualTo(4));
        for (final stage in result.configurations) {
          if (!stage.isGroupStage ||
              !['round_robin', 'swiss'].contains(stage.groupPlayType)) {
            expect(stage.gameFormat.allowsDraws, isFalse);
          }
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  final parameters = TournamentPlanningParameters.fromValues({
    PlanningParameter.maximumSuggestions: 64,
  });
  test('multi-group Swiss duration includes every group round', () {
    final stage = TournamentStage(
      name: '2 × 20 Swiss',
      type: 'swiss',
      groupCount: 2,
      groupSizes: const [20, 20],
      groupPlayType: 'swiss',
      groupPlayTypes: const ['swiss', 'swiss'],
      groupRoundRobinRepeats: const [5, 5],
      fixedQualifiersByGroup: const [8, 8],
      qualifiedParticipantCount: 16,
    );

    final estimate = const ConfigurationDurationEstimator().preview(
      [stage],
      4,
      parameters,
    )!;

    expect(estimate.totalMatches, 100);
    expect(estimate.matchEndSeconds, isNotEmpty);
  });
  TournamentPlanningRequest request({int stages = 1, bool groups = false}) =>
      TournamentPlanningRequest(
        players: 8,
        boards: 2,
        minimumMatchesPerPlayer: 0,
        minimumMinutes: 0,
        maximumMinutes: 100000,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 2,
        maximumStages: stages,
        maximumLives: 4,
        requireGroupPhase: groups,
      );
  test(
    'all production modes are searched and estimate matches production',
    () async {
      final results = await ExpandedFormatPlanner(
        parameters: parameters,
      ).suggest(request());
      expect(
        results.map((s) => s.configurations.first.type).toSet(),
        containsAll([
          'groups',
          'single_knockout',
          'double_knockout',
          'kratzer',
        ]),
      );
      expect(
        results
            .where((s) => s.configurations.first.type == 'groups')
            .map((s) => s.configurations.first.groupPlayType),
        contains('round_robin'),
      );
      expect(
        TournamentPlanningRequest.modeLabels.keys,
        isNot(contains('groups:mini_knockout')),
      );
      expect(
        TournamentPlanningRequest.modeLabels.keys,
        isNot(contains('groups:double_knockout')),
      );
      expect(
        TournamentPlanningRequest.modeLabels.keys,
        isNot(contains('groups:triple_knockout')),
      );
      for (final result in results) {
        final estimate = const ConfigurationDurationEstimator().preview(
          result.configurations,
          2,
          parameters,
          finalQualifiers: result.configurations.last.qualifiedParticipantCount,
        )!;
        expect(result.totalMatches, estimate.totalMatches);
        expect(result.estimatedMinutes, estimate.minutes);
      }
    },
  );
  test('Kratzer is never recommended as a follow-up stage', () async {
    final results = await ExpandedFormatPlanner(
      parameters: parameters,
    ).suggest(request(stages: 3), allResults: true);

    expect(results, isNotEmpty);
    for (final suggestion in results) {
      expect(
        suggestion.configurations
            .skip(1)
            .any((stage) => stage.type == 'kratzer'),
        isFalse,
      );
    }
  });
  test('Swiss recommendations preserve synchronous round waiting', () async {
    final swissParameters = TournamentPlanningParameters.fromValues({
      PlanningParameter.maximumSuggestions: 64,
      PlanningParameter.minutes501DoubleOut: 10,
      PlanningParameter.boardIdleMinutes: 4,
      PlanningParameter.swissRoundWaitMinutes: 0,
    });
    final results = await ExpandedFormatPlanner(parameters: swissParameters)
        .suggest(
          const TournamentPlanningRequest(
            players: 10,
            boards: 4,
            minimumMatchesPerPlayer: 1,
            minimumMinutes: 0,
            maximumMinutes: 1000,
            targetMinutes: 1,
            x01Selection: '501',
            checkoutType: 'double_out',
            maximumGroups: 1,
            maximumStages: 1,
            requireGroupPhase: true,
            enabledModes: {'groups:swiss'},
            bestOfLegs: 3,
            lockLegsFormat: true,
          ),
        );

    final swiss = results.singleWhere(
      (suggestion) =>
          suggestion.configurations.single.qualifiedParticipantCount != 0,
    );
    expect(swiss.configurations.single.groupPlayType, 'swiss');
    expect(swiss.estimatedMinutes, 244);
    expect(
      const ConfigurationDurationEstimator()
          .preview(
            swiss.configurations,
            4,
            swissParameters,
            finalQualifiers:
                swiss.configurations.last.qualifiedParticipantCount,
          )!
          .minutes,
      swiss.estimatedMinutes,
    );
  });
  test('Swiss suggestions support several groups at every stage', () async {
    final results = await ExpandedFormatPlanner(parameters: parameters).suggest(
      const TournamentPlanningRequest(
        players: 24,
        boards: 4,
        minimumMatchesPerPlayer: 1,
        minimumMinutes: 0,
        maximumMinutes: 1000,
        targetMinutes: 1,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 4,
        maximumStages: 2,
        requireGroupPhase: true,
        enabledModes: {'groups:swiss', 'single_knockout'},
      ),
      allResults: true,
    );
    final swissSuggestions = results
        .where(
          (suggestion) => suggestion.configurations.any(
            (stage) => stage.groupPlayType == 'swiss',
          ),
        )
        .toList();

    expect(swissSuggestions, isNotEmpty);
    expect(
      swissSuggestions.any(
        (suggestion) => suggestion.configurations.any(
          (stage) => stage.groupPlayType == 'swiss' && stage.groupCount! > 1,
        ),
      ),
      isTrue,
    );
    for (final suggestion in swissSuggestions) {
      for (final stage in suggestion.configurations.where(
        (stage) => stage.groupPlayType == 'swiss',
      )) {
        expect(stage.groupCount, lessThanOrEqualTo(8));
        expect(stage.groupCount, stage.groupSizes.length);
        expect(stage.groupSizes, everyElement(greaterThanOrEqualTo(3)));
      }
    }
  });
  test(
    'suggests a two-group Swiss playoff for four of twelve candidates',
    () async {
      final results = await ExpandedFormatPlanner(parameters: parameters)
          .suggest(
            const TournamentPlanningRequest(
              players: 40,
              boards: 4,
              minimumMatchesPerPlayer: 1,
              minimumMinutes: 0,
              maximumMinutes: 100000,
              targetMinutes: 1,
              x01Selection: '501',
              checkoutType: 'double_out',
              maximumGroups: 2,
              maximumStages: 3,
              requireGroupPhase: true,
              manualQualifiers: 16,
              preferredFinalStage: 'single_knockout',
              enabledModes: {
                'groups:swiss',
                'single_knockout',
                'qualification_playoff',
              },
            ),
            allResults: true,
          );
      final suggestion = results.firstWhere(
        (candidate) =>
            candidate.configurations.any(
              (stage) => stage.type == 'qualification_playoff',
            ) &&
            candidate.configurations.any(
              (stage) =>
                  stage.groupPlayType == 'swiss' &&
                  stage.groupSizes.length == 2 &&
                  stage.qualifiedParticipantCount == 16 &&
                  stage.qualificationPlaceStatuses.values
                          .where((status) => status == 'playoff')
                          .length ==
                      12,
            ),
      );
      final groupStage = suggestion.configurations.firstWhere(
        (stage) =>
            stage.groupPlayType == 'swiss' &&
            stage.groupSizes.length == 2 &&
            stage.qualifiedParticipantCount == 16 &&
            stage.qualificationPlaceStatuses.values
                    .where((status) => status == 'playoff')
                    .length ==
                12,
      );
      final playoffStage = suggestion.configurations.firstWhere(
        (stage) => stage.type == 'qualification_playoff',
      );
      expect(groupStage.groupSizes, [20, 20]);
      expect(
        groupStage.qualificationPlaceStatuses.values.where(
          (status) => status == 'playoff',
        ),
        hasLength(12),
      );
      expect(playoffStage.knockoutParticipantCount, 12);
      expect(playoffStage.knockoutAdvancingCount, 4);
      expect(playoffStage.qualifiedParticipantCount, 12);
      expect(suggestion.configurations.last.knockoutParticipantCount, 16);
    },
  );
  test(
    'a final group follow-up stage advances nobody',
    () async {
      final results = await ExpandedFormatPlanner(parameters: parameters)
          .suggest(
            const TournamentPlanningRequest(
              players: 16,
              boards: 4,
              minimumMatchesPerPlayer: 1,
              minimumMinutes: 0,
              maximumMinutes: 100000,
              targetMinutes: 1,
              x01Selection: '501',
              checkoutType: 'double_out',
              maximumGroups: 4,
              maximumStages: 2,
              requireGroupPhase: true,
              manualQualifiers: 8,
              enabledModes: {'groups:round_robin'},
              bestOfLegs: 1,
              lockLegsFormat: true,
            ),
            allResults: true,
          );

      expect(
        results.any(
          (suggestion) =>
              suggestion.configurations.length == 2 &&
              suggestion.configurations.first.groupCount == 4 &&
              suggestion.configurations.first.qualifiedParticipantCount == 8 &&
              suggestion.configurations.last.groupCount == 1 &&
              suggestion.configurations.last.groupSizes.single == 8 &&
              suggestion.configurations.last.qualifiedParticipantCount == 0,
        ),
        isTrue,
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'elimination and Swiss suggestions respect minimum field sizes',
    () async {
      Future<List<TournamentFormatSuggestion>> find({
        required int players,
        required Set<String> modes,
        bool requireGroup = false,
        int? qualifiers,
        int stages = 1,
      }) => ExpandedFormatPlanner(parameters: parameters).suggest(
        TournamentPlanningRequest(
          players: players,
          boards: 4,
          minimumMatchesPerPlayer: 0,
          minimumMinutes: 0,
          maximumMinutes: 1000,
          targetMinutes: 1,
          x01Selection: '501',
          checkoutType: 'double_out',
          maximumGroups: 4,
          maximumStages: stages,
          maximumLives: 5,
          requireGroupPhase: requireGroup,
          manualQualifiers: qualifiers,
          enabledModes: modes,
        ),
        allResults: true,
      );

      expect(await find(players: 7, modes: {'double_knockout'}), isEmpty);
      expect(await find(players: 8, modes: {'double_knockout'}), isNotEmpty);
      expect(await find(players: 15, modes: {'triple_knockout'}), isEmpty);
      expect(await find(players: 16, modes: {'triple_knockout'}), isNotEmpty);
      expect(
        await find(players: 7, modes: {'groups:swiss'}, requireGroup: true),
        isEmpty,
      );
      expect(
        await find(players: 8, modes: {'groups:swiss'}, requireGroup: true),
        isNotEmpty,
      );

      final grouped = await find(
        players: 12,
        modes: {'double_knockout'},
        requireGroup: true,
        qualifiers: 6,
        stages: 2,
      );
      expect(
        grouped.any(
          (suggestion) =>
              suggestion.configurations.last.type == 'double_knockout',
        ),
        isFalse,
      );
    },
  );

  test(
    'worst-case duration filtering omits out-of-range closest alternatives',
    () async {
      TournamentPlanningRequest request({
        required bool considerBestWorstCase,
      }) => TournamentPlanningRequest(
        players: 12,
        boards: 4,
        minimumMatchesPerPlayer: 0,
        minimumMinutes: 120,
        maximumMinutes: 180,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 2,
        maximumStages: 1,
        maximumLives: 5,
        considerBestWorstCase: considerBestWorstCase,
      );
      final planner = ExpandedFormatPlanner(parameters: parameters);
      final closestAlternatives = await planner.suggest(
        request(considerBestWorstCase: false),
        allResults: true,
      );
      expect(closestAlternatives, isNotEmpty);
      expect(
        closestAlternatives.any(
          (result) => result.durationSpan.maximumMinutes > 180,
        ),
        isTrue,
      );

      final results = await planner.suggest(
        request(considerBestWorstCase: true),
        allResults: true,
      );

      expect(results, isNotEmpty);
      expect(
        results.every(
          (result) =>
              result.durationSpan.minimumMinutes >= 120 &&
              result.durationSpan.maximumMinutes <= 180,
        ),
        isTrue,
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'multi-stage group requirement, qualification and distance progression',
    () async {
      final results = await ExpandedFormatPlanner(
        parameters: parameters,
      ).suggest(request(stages: 3, groups: true), allResults: true);
      expect(results, isNotEmpty);
      expect(results.any((s) => s.configurations.length == 3), isTrue);
      for (final result in results) {
        if (result.configurations.any(
          (stage) => stage.type == 'qualification_playoff',
        )) {
          continue;
        }
        final estimate = const ConfigurationDurationEstimator().preview(
          result.configurations,
          2,
          parameters,
          finalQualifiers: result.configurations.last.qualifiedParticipantCount,
        )!;
        expect(result.totalMatches, estimate.totalMatches);
        expect(result.estimatedMinutes, estimate.minutes);
        expect(result.configurations.any((s) => s.isGroupStage), isTrue);
        final t = CreatedTournament(
          name: 'Finder',
          players: [],
          stages: result.configurations,
          runStages: [],
        );
        final runtime = ProductionTournamentRuntime(t);
        var players = List.generate(
          8,
          (i) => TournamentPlayer.generated(i + 1),
        );
        for (var i = 0; i < t.stages.length; i++) {
          final stage = t.stages[i];
          if (stage.isGroupStage) {
            expect(stage.groupCount, lessThanOrEqualTo(2));
          }
          if (i > 0) {
            expect(
              isPlanningFormatProgressionAllowed(
                t.stages[i - 1].gameFormat,
                stage.gameFormat,
              ),
              isTrue,
            );
          }
          final run = runtime.build(stage, players);
          t.runStages.add(run);
          runtime.activate(i);
          runtime.advance();
          var guard = 0;
          while (runtime.hasOpen(run) && guard++ < 1000) {
            for (final m
                in runtime
                    .matches(run)
                    .where((m) => m.hasPlayers && !m.isResolved)) {
              m.homeLegs = stage.gameFormat.bestOfLegs ~/ 2 + 1;
              m.awayLegs = 0;
            }
            runtime.advance();
          }
          expect(runtime.hasOpen(run), isFalse);
          players = runtime
              .qualifiers(run)
              .take(stage.qualifiedParticipantCount!)
              .toList();
          expect(
            players.length,
            stage.qualifiedParticipantCount,
            reason:
                'Stage ${stage.toJson()} produced ${players.length} '
                'qualifiers from ${runtime.matches(run).length} matches.',
          );
        }
      }
    },
  );

  test(
    'manualQualifiers configures exact qualifiers and knockout byes (e.g. Top 6 for 12 players)',
    () async {
      final results = await const ExpandedFormatPlanner().suggest(
        const TournamentPlanningRequest(
          players: 12,
          boards: 2,
          minimumMatchesPerPlayer: 1,
          minimumMinutes: 0,
          maximumMinutes: 600,
          x01Selection: '501',
          checkoutType: 'double_out',
          maximumGroups: 2,
          maximumStages: 2,
          requireGroupPhase: true,
          preferredFinalStage: 'single_knockout',
          manualQualifiers: 6,
          bestOfLegs: 3,
          lockLegsFormat: true,
        ),
      );
      expect(results, isNotEmpty);
      final top6Plan = results.firstWhere(
        (s) =>
            s.configurations.length == 2 &&
            s.configurations.first.type == 'groups',
      );
      final groupStage = top6Plan.configurations.first;
      final koStage = top6Plan.configurations.last;

      expect(groupStage.qualifiedParticipantCount, 6);
      expect(koStage.knockoutParticipantCount, 6);
      expect(koStage.knockoutBracketSize, 8);
      expect(
        koStage.knockoutByeCount,
        2,
      ); // 2 group winners get byes into semifinals!
    },
  );

  test(
    'lockLegsFormat prevents downgrading to Best of 1 and enforces requested Best of Legs',
    () async {
      final results = await const ExpandedFormatPlanner().suggest(
        const TournamentPlanningRequest(
          players: 12,
          boards: 2,
          minimumMatchesPerPlayer: 1,
          minimumMinutes: 0,
          maximumMinutes: 600,
          x01Selection: '501',
          checkoutType: 'double_out',
          maximumGroups: 2,
          maximumStages: 2,
          requireGroupPhase: true,
          bestOfLegs: 3,
          lockLegsFormat: true,
        ),
      );
      expect(results, isNotEmpty);
      for (final result in results) {
        for (final stage in result.configurations) {
          expect(stage.gameFormat.bestOfLegs, 3);
        }
      }
    },
  );

  TournamentPlanningRequest finderRequest({required int players}) =>
      TournamentPlanningRequest(
        players: players,
        boards: 4,
        minimumMatchesPerPlayer: 1,
        minimumMinutes: 0,
        maximumMinutes: 100000,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 2,
        maximumStages: 2,
        requireGroupPhase: true,
        enabledModes: {'groups:round_robin', 'single_knockout'},
      );

  test(
    'automatic qualification advances boards * 2 players (14 players / 4 boards => 8)',
    () async {
      final results = await ExpandedFormatPlanner(
        parameters: parameters,
      ).suggest(finderRequest(players: 14), allResults: true);

      expect(results, isNotEmpty);
      final groupStages = results
          .map((suggestion) => suggestion.configurations.first)
          .where((stage) => stage.isGroupStage)
          .toList();
      expect(groupStages, isNotEmpty);
      final multiGroupTargets = groupStages
          .where((stage) => (stage.groupCount ?? 0) > 1)
          .map((stage) => stage.qualifiedParticipantCount)
          .where((count) => count != 0)
          .toSet();
      expect(
        multiGroupTargets,
        containsAll([4, 8]),
        reason: '14 players on 4 boards must advance two players per board.',
      );
      for (final stage in groupStages.where(
        (stage) =>
            (stage.groupCount ?? 0) > 1 && stage.qualifiedParticipantCount != 0,
      )) {
        expect(
          stage.fixedQualifiersByGroup.fold<int>(
            0,
            (sum, count) => sum + count,
          ),
          stage.qualifiedParticipantCount,
        );
        expect(stage.fixedQualifiersByGroup, hasLength(stage.groupCount!));
      }
      expect(
        groupStages.map((s) => s.qualifiedParticipantCount),
        isNot(contains(6)),
      );
    },
  );

  test(
    'automatic qualification never advances all players (8 players / 4 boards)',
    () async {
      final results = await ExpandedFormatPlanner(
        parameters: parameters,
      ).suggest(finderRequest(players: 8), allResults: true);

      expect(results, isNotEmpty);
      for (final suggestion in results) {
        for (final stage in suggestion.configurations) {
          expect(stage.qualifiedParticipantCount, isNot(8));
          if (stage.isGroupStage) {
            final qualified = stage.fixedQualifiersByGroup.fold<int>(
              0,
              (sum, count) => sum + count,
            );
            expect(stage.qualifiedParticipantCount, lessThan(8));
            expect(qualified, lessThan(8));
          }
        }
      }
      expect(
        results.any(
          (suggestion) =>
              suggestion.configurations.first.isGroupStage &&
              suggestion.configurations.first.qualifiedParticipantCount == 4,
        ),
        isTrue,
      );
    },
  );

  test(
    '9-player ranking prefers one round robin and exact group count',
    () async {
      final results = await ExpandedFormatPlanner(parameters: parameters)
          .suggest(
            const TournamentPlanningRequest(
              players: 9,
              boards: 4,
              minimumMatchesPerPlayer: 2,
              minimumMinutes: 90,
              maximumMinutes: 240,
              targetMinutes: 180,
              x01Selection: '501',
              checkoutType: 'double_out',
              maximumGroups: 1,
              exactGroupCount: true,
              maximumStages: 2,
              requireGroupPhase: true,
              manualQualifiers: 4,
              enabledModes: {
                'groups:round_robin',
                'groups:double_round_robin',
                'groups:swiss',
                'single_knockout',
              },
            ),
            allResults: true,
          );

      expect(results, isNotEmpty);
      final first = results.first;
      expect(first.configurations.first.isGroupStage, isTrue);
      expect(first.configurations.first.groupCount, 1);
      expect(first.configurations.first.groupRoundRobinRepeats, [1]);
      expect(
        first.configurations.any((stage) => stage.type == 'single_knockout'),
        isTrue,
      );
      expect(
        first.configurations
            .where((stage) => stage.type == 'single_knockout')
            .every((stage) => stage.placementPlaces.contains(3)),
        isTrue,
      );
      expect(
        results.any(
          (suggestion) =>
              suggestion.configurations.first.groupCount == 2 &&
              suggestion.configurations.first.groupRoundRobinRepeats.every(
                (repeat) => repeat == 2,
              ),
        ),
        isFalse,
      );
    },
  );

  test('12-player 4-board search considers a top-8 KO final', () async {
    final results = await ExpandedFormatPlanner(parameters: parameters).suggest(
      const TournamentPlanningRequest(
        players: 12,
        boards: 4,
        minimumMatchesPerPlayer: 2,
        minimumMinutes: 120,
        maximumMinutes: 300,
        targetMinutes: 210,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 2,
        maximumStages: 2,
        requireGroupPhase: true,
        enabledModes: {'groups:round_robin', 'groups:swiss', 'single_knockout'},
        manualQualifiers: 8,
      ),
      allResults: true,
    );

    expect(results, isNotEmpty);
    expect(
      results.any(
        (suggestion) =>
            suggestion.configurations.last.type == 'single_knockout' &&
            suggestion.configurations.last.knockoutParticipantCount == 8,
      ),
      isTrue,
    );
  });

  test(
    'Egal and progression prefer Bo3/Bo5 and reject descending distances',
    () {
      final bo3 = const TournamentGameFormat(bestOfLegs: 3);
      final bo5 = const TournamentGameFormat(bestOfLegs: 5);
      expect(isPlanningFormatProgressionAllowed(bo3, bo5), isTrue);
      expect(isPlanningFormatProgressionAllowed(bo5, bo3), isFalse);
      expect(isPlanningFormatProgressionAllowed(bo3, bo3), isTrue);
      expect(isPlanningFormatProgressionAllowed(bo5, bo5), isTrue);
    },
  );

  test('9-player automatic final candidates prefer clean Top 4', () async {
    final results = await ExpandedFormatPlanner(parameters: parameters).suggest(
      const TournamentPlanningRequest(
        players: 9,
        boards: 4,
        minimumMatchesPerPlayer: 1,
        minimumMinutes: 150,
        maximumMinutes: 210,
        targetMinutes: 180,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 1,
        exactGroupCount: true,
        maximumStages: 2,
        requireGroupPhase: true,
        enabledModes: {'groups:round_robin', 'single_knockout'},
      ),
      allResults: true,
    );

    expect(results, isNotEmpty);
    final knockoutCandidates = results
        .map(
          (suggestion) => suggestion.configurations.where(
            (stage) => stage.type.contains('knockout'),
          ),
        )
        .expand((stages) => stages)
        .map((stage) => stage.knockoutParticipantCount)
        .whereType<int>()
        .toSet();
    expect(knockoutCandidates, isNot(contains(2)));
    expect(knockoutCandidates, isNot(contains(3)));
    expect(knockoutCandidates, isNot(contains(5)));
    expect(knockoutCandidates, contains(4));

    final first = results.first;
    expect(first.configurations.first.groupCount, 1);
    expect(first.configurations.last.type, 'single_knockout');
  });

  test('target duration 3:04 outranks 2:31 with comparable quality', () {
    const request = TournamentPlanningRequest(
      players: 9,
      boards: 4,
      minimumMatchesPerPlayer: 1,
      minimumMinutes: 150,
      maximumMinutes: 210,
      targetMinutes: 180,
      x01Selection: '501',
      checkoutType: 'double_out',
      maximumGroups: 1,
      exactGroupCount: true,
      maximumStages: 2,
      considerKnockout: true,
    );
    const stage = TournamentStage(
      name: '1 Gruppe',
      type: 'groups',
      groupCount: 1,
      groupSizes: [9],
      groupPlayType: 'round_robin',
      qualifiedParticipantCount: 4,
      gameFormat: TournamentGameFormat(bestOfLegs: 3),
    );
    TournamentFormatSuggestion suggestion(int minutes) =>
        TournamentFormatSuggestion(
          title: '1 Gruppe',
          stages: const [
            PlannedStage(
              type: 'groups',
              groupCount: 1,
              format: TournamentGameFormat(bestOfLegs: 3),
            ),
          ],
          configurations: const [stage],
          stageMatchCounts: const [36],
          minimumMatchesPerPlayer: 8,
          totalMatches: 36,
          estimatedMinutes: minutes,
          effectiveBoards: 4,
          participantCount: 9,
          boardCount: 4,
        );

    final nearTarget = const FormatQualityEvaluator().evaluate(
      suggestion(184),
      request,
    );
    final nearMinimum = const FormatQualityEvaluator().evaluate(
      suggestion(151),
      request,
    );
    expect(nearTarget.timeScore, lessThan(nearMinimum.timeScore));
  });

  test('16-player search prefers clean grouped Top 8 or Top 16', () async {
    final results = await ExpandedFormatPlanner(parameters: parameters).suggest(
      const TournamentPlanningRequest(
        players: 16,
        boards: 4,
        minimumMatchesPerPlayer: 2,
        minimumMinutes: 180,
        maximumMinutes: 420,
        targetMinutes: 300,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 4,
        maximumStages: 2,
        requireGroupPhase: true,
        considerKnockout: true,
        enabledModes: {'groups:round_robin', 'groups:swiss', 'single_knockout'},
      ),
      allResults: true,
    );

    expect(results, isNotEmpty);
    final first = results.first;
    expect(first.configurations.first.isGroupStage, isTrue);
    expect(first.configurations.last.type, 'single_knockout');
    expect(
      [8, 16].contains(first.configurations.last.knockoutParticipantCount),
      isTrue,
    );
  });

  test('considerKnockout false excludes every knockout candidate', () async {
    final results = await ExpandedFormatPlanner(parameters: parameters).suggest(
      const TournamentPlanningRequest(
        players: 12,
        boards: 4,
        minimumMatchesPerPlayer: 1,
        minimumMinutes: 120,
        maximumMinutes: 300,
        targetMinutes: 180,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 2,
        maximumStages: 3,
        considerKnockout: false,
        enabledModes: {'groups:round_robin', 'groups:swiss', 'single_knockout'},
      ),
      allResults: true,
    );

    expect(results, isNotEmpty);
    expect(
      results.every(
        (suggestion) => suggestion.configurations.every(
          (stage) => !stage.type.contains('knockout'),
        ),
      ),
      isTrue,
    );
  });

  test('KO never precedes a later group or Swiss stage', () async {
    final results = await ExpandedFormatPlanner(parameters: parameters).suggest(
      const TournamentPlanningRequest(
        players: 12,
        boards: 4,
        minimumMatchesPerPlayer: 0,
        minimumMinutes: 0,
        maximumMinutes: 100000,
        targetMinutes: 180,
        x01Selection: '501',
        checkoutType: 'double_out',
        maximumGroups: 2,
        maximumStages: 3,
        enabledModes: {'groups:round_robin', 'groups:swiss', 'single_knockout'},
      ),
      allResults: true,
    );

    for (final suggestion in results) {
      final types = suggestion.configurations
          .map((stage) => stage.type)
          .toList();
      for (var index = 0; index < types.length; index++) {
        if (types[index].contains('knockout')) {
          expect(index, types.length - 1);
        }
      }
    }
  });
}
