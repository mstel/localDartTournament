import 'dart:math' show min;

import '../../../tournament_workspace.dart' show ProductionTournamentRuntime;
import '../domain/tournament_models.dart';
import '../domain/tournament_format_planner.dart';
import '../domain/tournament_planning_parameters.dart';
import '../domain/engines/board_scheduling_engine.dart';
import '../domain/engines/tournament_engine.dart';
import '../modes/swiss/swiss_engine.dart';
import '../modes/triple_ko/triple_ko_engine.dart';

class ConfigurationEstimate {
  const ConfigurationEstimate(
    this.minutes,
    this.totalMatches,
    this.minimumMatches,
    this.variableMatches, {
    this.matchEndSeconds = const [],
    this.waitMinutes = 0,
    this.minimumMinutes = 0,
    this.planningParameterSnapshot,
  });
  final int minutes, totalMatches, minimumMatches;
  final bool variableMatches;
  final List<int> matchEndSeconds;
  final double waitMinutes;
  final int minimumMinutes;
  final Map<String, num>? planningParameterSnapshot;
}

/// Uses an isolated production runtime; never mutates or saves the draft.
class ConfigurationDurationEstimator {
  const ConfigurationDurationEstimator();

  int? estimate(
    List<TournamentStage> stages,
    int boards,
    TournamentPlanningParameters parameters, {
    Map<String, double> historicalMatchMinutesByFormat = const {},
  }) => preview(
    stages,
    boards,
    parameters,
    historicalMatchMinutesByFormat: historicalMatchMinutesByFormat,
  )?.minutes;

  ConfigurationEstimate? preview(
    List<TournamentStage> stages,
    int boards,
    TournamentPlanningParameters parameters, {
    int? finalQualifiers,
    Map<String, double> historicalMatchMinutesByFormat = const {},
  }) {
    if (stages.isEmpty || boards < 1) return null;
    if (exceedsAutomaticEstimateLimit(stages)) return null;
    final tournament = CreatedTournament(
      name: 'Zeitvorschau',
      players: [],
      stages: [
        ...stages,
        if (finalQualifiers != null && finalQualifiers > 1)
          TournamentStage(
            name: 'Folgeetappe',
            type: 'single_knockout',
            knockoutParticipantCount: finalQualifiers,
          ),
      ],
      runStages: [],
    );
    final runtime = ProductionTournamentRuntime(tournament);
    final planner = TournamentFormatPlanner(parameters: parameters);
    var minutes = 0.0;
    var waitMinutes = 0.0;
    final matchEndSeconds = <int>[];
    var totalMatches = 0;
    var minimumMatches = 0;
    var minimumDurationMinutes = 0.0;
    var allParticipantsReachStage = true;
    var variableMatches = false;
    var hasScheduledBlocks = false;
    double historicalOrConfiguredMatchMinutes(TournamentGameFormat format) {
      final key =
          '${format.x01Score}|${format.checkoutType}|'
          '${format.bestOfLegs}|${format.bestOfSets}';
      final empirical = historicalMatchMinutesByFormat[key];
      if (empirical != null && empirical >= 1) return empirical;
      return planner.estimatedMatchMinutes(format);
    }

    for (var index = 0; index < stages.length; index++) {
      final config = stages[index];
      final count = config.isGroupStage
          ? config.groupSizes.fold<int>(0, (sum, size) => sum + size)
          : config.knockoutParticipantCount ?? 0;
      final incomingCount = config.type == 'qualification_playoff'
          ? count + (config.qualifiedParticipantCount ?? 0)
          : count;
      if (incomingCount < 2) return null;
      final stage = runtime.build(
        config,
        List.generate(incomingCount, (i) => TournamentPlayer.generated(i + 1)),
      );
      final minimumStageMatches = _minimumStageMatchCount(config, stage);
      if (minimumStageMatches > 0) {
        minimumDurationMinutes +=
            (minimumStageMatches / boards).ceil() *
            historicalOrConfiguredMatchMinutes(config.gameFormat);
      }
      tournament.runStages.add(stage);
      runtime.activate(index);
      runtime.advance();
      final swissRounds = <int>{};
      if (allParticipantsReachStage) {
        minimumMatches += _minimum(config, stage);
      }
      if (index + 1 < stages.length) {
        final next = stages[index + 1];
        final nextCount = next.isGroupStage
            ? next.groupSizes.fold<int>(0, (a, b) => a + b)
            : next.type == 'qualification_playoff'
            ? (next.knockoutParticipantCount ?? 0) +
                  (next.qualifiedParticipantCount ?? 0)
            : next.knockoutParticipantCount ?? 0;
        allParticipantsReachStage =
            allParticipantsReachStage && nextCount == count;
      }
      variableMatches |=
          config.lossLimit > 1 ||
          (stage is GroupTournamentRunStage &&
              stage.groups.any((g) => g.eliminationLossLimit > 1));
      if (stage is GroupTournamentRunStage &&
          stage.groups.isNotEmpty &&
          stage.groups.every((group) => group.playType == 'swiss')) {
        final rounds =
            stage.groups
                .expand((group) => group.matches.map((match) => match.round))
                .toSet()
                .toList()
              ..sort();
        final matchMinutes = historicalOrConfiguredMatchMinutes(
          config.gameFormat,
        );
        for (final round in rounds) {
          final matchesPerRound = stage.groups
              .where(
                (group) => group.matches.any((match) => match.round == round),
              )
              .fold<int>(
                0,
                (total, group) => total + group.players.length ~/ 2,
              );
          if (round > 1) {
            final reserve = parameters.value(
              PlanningParameter.swissRoundWaitMinutes,
            );
            minutes += reserve;
            waitMinutes += reserve;
          }
          if (matchesPerRound > 0 && (hasScheduledBlocks || round > 1)) {
            minutes += parameters.boardIdleMinutes;
            waitMinutes += parameters.boardIdleMinutes;
          }
          final batches = (matchesPerRound + boards - 1) ~/ boards;
          for (var batch = 0; batch < batches; batch++) {
            if (batch > 0) {
              minutes += parameters.boardIdleMinutes;
              waitMinutes += parameters.boardIdleMinutes;
            }
            final batchMatches = min(boards, matchesPerRound - batch * boards);
            minutes += matchMinutes;
            matchEndSeconds.addAll(
              List.filled(batchMatches, (minutes * 60).round()),
            );
          }

          // A partial final batch leaves boards waiting for its last match
          // before the synchronous Swiss round barrier can open.
          if (matchesPerRound % boards != 0) {
            minutes += parameters.boardIdleMinutes;
            waitMinutes += parameters.boardIdleMinutes;
          }
          totalMatches += matchesPerRound;
        }
        hasScheduledBlocks = hasScheduledBlocks || rounds.isNotEmpty;
        continue;
      }
      if (stage is GroupTournamentRunStage &&
          stage.groups.every((group) => group.playType == 'round_robin')) {
        final entries = [
          for (final group in stage.groups)
            for (final match in group.matches)
              PlayEntry(match, index, group.name),
        ];
        final schedule = const BoardSchedulingEngine().schedule(
          all: entries,
          ready: entries,
          boardCount: boards,
        );
        final slots = schedule.isEmpty ? 0 : schedule.last.block + 1;
        final matchMinutes = historicalOrConfiguredMatchMinutes(
          config.gameFormat,
        );
        if (slots > 0 && hasScheduledBlocks) {
          minutes += parameters.boardIdleMinutes;
          waitMinutes += parameters.boardIdleMinutes;
        }
        for (final assignment in schedule) {
          matchEndSeconds.add(
            ((minutes +
                        (assignment.block + 1) * matchMinutes +
                        assignment.block * parameters.boardIdleMinutes) *
                    60)
                .round(),
          );
        }
        if (slots > 0) {
          final boardWait = (slots - 1) * parameters.boardIdleMinutes;
          minutes += slots * matchMinutes + boardWait;
          waitMinutes += boardWait;
          hasScheduledBlocks = true;
        }
        totalMatches += entries.where((e) => e.match.hasPlayers).length;
        continue;
      }
      var blocks = 0;
      while (runtime.hasOpen(stage)) {
        final all = runtime
            .matches(stage)
            .map((match) => PlayEntry(match, index, config.name))
            .toList();
        final ready = all
            .where((entry) => entry.match.hasPlayers && !entry.match.isResolved)
            .toList();
        if (stage is GroupTournamentRunStage) {
          for (final group in stage.groups.where(
            (g) => g.playType == 'swiss',
          )) {
            for (final match in group.matches.where(
              (m) => m.hasPlayers && !m.isResolved && m.round > 1,
            )) {
              if (swissRounds.add(match.round)) {
                final reserve = parameters.value(
                  PlanningParameter.swissRoundWaitMinutes,
                );
                minutes += reserve;
                waitMinutes += reserve;
              }
            }
          }
        }
        if (ready.isEmpty || blocks > 10000) return null;
        final schedule = const BoardSchedulingEngine().schedule(
          all: all,
          ready: ready,
          finished: all.where((entry) => entry.match.hasResult).toList(),
          boardCount: boards,
        );
        final batch = schedule.where((assignment) => assignment.block == 0);
        if (batch.isEmpty) return null;
        final boardWait = blocks > 0 || hasScheduledBlocks
            ? parameters.boardIdleMinutes
            : 0;
        minutes += boardWait;
        waitMinutes += boardWait;
        final matchMinutes = historicalOrConfiguredMatchMinutes(
          config.gameFormat,
        );
        minutes += matchMinutes;
        for (final assignment in batch) {
          matchEndSeconds.add((minutes * 60).round());
          totalMatches++;
          final match = assignment.entry.match;
          // Deterministic representative results, not predictions of winners.
          match.homeLegs = config.gameFormat.bestOfLegs ~/ 2 + 1;
          match.awayLegs = 0;
          if (config.gameFormat.bestOfSets > 1) {
            match.homeSets = config.gameFormat.bestOfSets ~/ 2 + 1;
            match.awaySets = 0;
          }
        }
        blocks++;
        runtime.advance();
      }
      hasScheduledBlocks = hasScheduledBlocks || blocks > 0;
    }
    final estimatedMinutes = (minutes - 1e-9).ceil();
    final minimumEstimate = variableMatches
        ? min(minimumDurationMinutes.ceil(), estimatedMinutes).toInt()
        : estimatedMinutes;
    return ConfigurationEstimate(
      estimatedMinutes,
      totalMatches,
      minimumMatches,
      variableMatches,
      matchEndSeconds: matchEndSeconds..sort(),
      waitMinutes: waitMinutes,
      minimumMinutes: minimumEstimate,
      planningParameterSnapshot: parameters.toJson(),
    );
  }

  static bool exceedsAutomaticEstimateLimit(List<TournamentStage> stages) {
    for (final config in stages) {
      var matchCount = 0;
      if (config.isGroupStage) {
        for (var index = 0; index < config.groupSizes.length; index++) {
          final groupSize = config.groupSizes[index];
          final playType = index < config.groupPlayTypes.length
              ? config.groupPlayTypes[index]
              : config.groupPlayType;
          final repeats = index < config.groupRoundRobinRepeats.length
              ? config.groupRoundRobinRepeats[index]
              : 1;
          matchCount += switch (playType) {
            'swiss' =>
              ((groupSize + 1) ~/ 2) *
                  repeats.clamp(
                    1,
                    SwissEngine.maximumRounds(groupSize) < 1
                        ? 1
                        : SwissEngine.maximumRounds(groupSize),
                  ),
            'round_robin' => tournamentEngine.roundRobinMatchCount(
              groupSize,
              repeats,
              maxGamesPerPlayer: config.maxGamesForGroup(index),
            ),
            'mini_knockout' => tournamentEngine.knockoutMatchSlotCount(
              groupSize,
            ),
            'double_knockout' =>
              tournamentEngine.doubleEliminationMatchSlotCount(groupSize),
            'triple_knockout' => TripleKoEngine.materializedMatchSlotCount(
              groupSize,
            ),
            _ => tournamentEngine.knockoutMatchSlotCount(groupSize),
          };
          if (matchCount > TournamentEngine.maximumMatchesPerPhase) {
            return true;
          }
        }
      } else {
        final participantCount = config.knockoutParticipantCount ?? 0;
        matchCount = switch (config.type) {
          'double_knockout' => tournamentEngine.doubleEliminationMatchSlotCount(
            participantCount,
          ),
          'triple_knockout' => TripleKoEngine.materializedMatchSlotCount(
            participantCount,
            lossLimit: config.lossLimit,
          ),
          'kratzer' => participantCount * config.lossLimit,
          _ => tournamentEngine.knockoutMatchSlotCount(participantCount),
        };
        if (matchCount > TournamentEngine.maximumMatchesPerPhase) {
          return true;
        }
      }
    }
    return false;
  }

  int _minimumStageMatchCount(
    TournamentStage config,
    TournamentRunStage stage,
  ) {
    if (stage is GroupTournamentRunStage) {
      var matches = 0;
      for (var index = 0; index < stage.groups.length; index++) {
        final group = stage.groups[index];
        if (group.playType == 'swiss') {
          matches +=
              (group.players.length ~/ 2) *
              group.matches.map((match) => match.round).toSet().length;
          continue;
        }
        if (group.playType == 'round_robin') {
          matches += group.matches.where((match) => match.hasPlayers).length;
          continue;
        }
        final qualifiers = index < config.fixedQualifiersByGroup.length
            ? config.fixedQualifiersByGroup[index].clamp(
                1,
                group.players.length,
              )
            : 1;
        matches += _minimumEliminationMatches(
          group.players.length,
          qualifiers,
          group.eliminationLossLimit,
        );
      }
      return matches;
    }
    return _minimumEliminationMatches(
      config.knockoutParticipantCount ?? 0,
      (config.knockoutAdvancingCount ?? config.qualifiedParticipantCount ?? 1)
          .clamp(1, 1000000),
      config.lossLimit,
    );
  }

  int _minimumEliminationMatches(int players, int qualifiers, int lives) {
    if (players <= qualifiers) return 0;
    return ((players - qualifiers) * lives + 1) ~/ 2;
  }

  // A safe lower bound, including the shortest winning path with byes.
  // Later stages only contribute when every initial entrant reaches them.
  int _eliminationMinimum(
    int players,
    int qualifiers,
    int lives,
    bool finalEnds,
  ) {
    if (players <= qualifiers || players < 2) return 0;
    var rounds = 0;
    var remaining = players;
    while (remaining >= 2 * qualifiers) {
      rounds++;
      remaining ~/= 2;
    }
    return rounds < lives ? rounds : lives;
  }

  int _minimum(TournamentStage config, TournamentRunStage stage) {
    if (stage is GroupTournamentRunStage) {
      var minimum = 1 << 30;
      for (var i = 0; i < stage.groups.length; i++) {
        final group = stage.groups[i];
        final games = group.playType == 'swiss'
            ? group.matches.map((m) => m.round).toSet().length -
                  (group.players.length.isOdd ? 1 : 0)
            : group.playType == 'round_robin'
            ? group.players
                  .map(
                    (p) => group.matches
                        .where(
                          (m) =>
                              m.hasPlayers &&
                              (m.homePlayer == p || m.awayPlayer == p),
                        )
                        .length,
                  )
                  .fold<int>(1 << 30, (a, b) => a < b ? a : b)
            : _eliminationMinimum(
                group.players.length,
                i < config.fixedQualifiersByGroup.length
                    ? config.fixedQualifiersByGroup[i].clamp(
                        1,
                        group.players.length,
                      )
                    : 1,
                group.eliminationLossLimit,
                group.finalEndsTournament,
              );
        if (games < minimum) minimum = games;
      }
      return minimum == 1 << 30 ? 0 : minimum;
    }
    return _eliminationMinimum(
      config.knockoutParticipantCount ?? 0,
      (config.knockoutAdvancingCount ?? config.qualifiedParticipantCount ?? 1)
          .clamp(1, 1000000),
      config.lossLimit,
      config.finalEndsTournament,
    );
  }
}
