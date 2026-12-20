import 'dart:math';
import '../domain/tournament_models.dart';
import '../domain/tournament_planning_parameters.dart';
import '../domain/tournament_format_planner.dart';
import 'configuration_duration_estimator.dart';
import 'order_of_play/order_of_play_controller.dart';
import '../../league/application/league_board_runtime.dart';
import '../../settings/data/planning_settings_storage.dart';

class TournamentTiming {
  static const historicalMatchSampleMinimum = 5;

  static Map<String, double> historicalMatchMinutesByFormat(
    List<CreatedTournament> tournaments,
  ) {
    final samples = <String, List<double>>{};
    for (final tournament in tournaments) {
      for (
        var stageIndex = 0;
        stageIndex < tournament.runStages.length;
        stageIndex++
      ) {
        if (stageIndex >= tournament.stages.length) continue;
        final format = tournament.stages[stageIndex].gameFormat;
        final stageMatches = matches(tournament, stageIndex: stageIndex);
        for (final match in stageMatches) {
          if (!match.hasResult ||
              match.isAnnulled ||
              match.startedAt == null ||
              match.finishedAt == null ||
              match.finishedAt!.isBefore(match.startedAt!)) {
            continue;
          }
          final seconds = match.finishedAt!
              .difference(match.startedAt!)
              .inSeconds;
          if (seconds < 1) continue;
          samples
              .putIfAbsent(_formatDurationKey(format), () => [])
              .add(seconds / 60);
        }
      }
    }
    final result = <String, double>{};
    for (final entry in samples.entries) {
      if (entry.value.length < historicalMatchSampleMinimum) continue;
      final sorted = List<double>.of(entry.value)..sort();
      final middle = sorted.length ~/ 2;
      result[entry.key] = sorted.length.isOdd
          ? sorted[middle]
          : (sorted[middle - 1] + sorted[middle]) / 2;
    }
    return result;
  }

  static String formatDurationKey(TournamentGameFormat format) =>
      _formatDurationKey(format);

  static String _formatDurationKey(TournamentGameFormat format) =>
      '${format.x01Score}|${format.checkoutType}|'
      '${format.bestOfLegs}|${format.bestOfSets}';
  static Future<void> prepare(
    CreatedTournament tournament, {
    TournamentPlanningParameters? parameters,
  }) async {
    if (tournament.reopenedForCorrections) return;
    final games = matches(tournament);
    final firstResult = games.any(
      (match) => match.hasResult && match.finishedAt != null,
    );
    if (tournament.startedAt == null && !firstResult) {
      return;
    }
    var effectiveParameters = parameters;
    if (effectiveParameters == null &&
        (tournament.plannedMinutes == null || tournament.startedAt == null)) {
      try {
        effectiveParameters = await PlanningSettingsStorage().load();
      } catch (_) {
        // Timing must not prevent saving a match result.
      }
    }
    effectiveParameters ??= const TournamentPlanningParameters();
    if (tournament.startedAt == null) {
      startFromFirstResult(tournament, effectiveParameters, games: games);
    }
    capture(tournament, effectiveParameters, games: games);
  }

  static List<GroupMatch> matches(
    CreatedTournament tournament, {
    int? stageIndex,
  }) {
    if (stageIndex != null) {
      if (stageIndex < 0 || stageIndex >= tournament.runStages.length) {
        return const [];
      }
      final stage = tournament.runStages[stageIndex];
      if (stage is GroupTournamentRunStage) {
        return [
          for (final group in stage.groups) ...group.matches,
          for (final group in stage.groups) ...group.placementMatches,
          for (final group in stage.groups)
            ...group.knockoutRounds.expand((round) => round),
        ];
      }
      if (stage is KnockoutTournamentRunStage) {
        return [
          for (final round in stage.rounds) ...round,
          ...stage.placementMatches,
        ];
      }
      return const [];
    }
    return tournament.leagueMatch != null
        ? LeagueBoardRuntime(tournament).matches
        : const OrderOfPlayController()
              .entries(tournament)
              .map((e) => e.match)
              .toList();
  }

  /// Alle Partien, die von Anfang an im Spielplan vorgesehen sind.
  ///
  /// KO-Runden nach der ersten Runde und Platzierungsspiele zählen auch
  /// dann, wenn ihre Teilnehmer noch offen sind. Dadurch ergibt eine
  /// 16er-Gruppenphase mit Top-8-KO sofort 35 + 8 = 43 Partien.
  static List<GroupMatch> scheduledMatches(CreatedTournament tournament) {
    final all = matches(tournament);
    final alwaysScheduled = <GroupMatch>{};
    for (final stage in tournament.runStages) {
      if (stage is! KnockoutTournamentRunStage) continue;
      for (var roundIndex = 1; roundIndex < stage.rounds.length; roundIndex++) {
        alwaysScheduled.addAll(stage.rounds[roundIndex]);
      }
      alwaysScheduled.addAll(stage.placementMatches);
    }
    return all
        .where(
          (match) =>
              !match.isAnnulled &&
              (match.hasPlayers || alwaysScheduled.contains(match)),
        )
        .toList();
  }

  /// Moves all recorded match timestamps by a whole number of local calendar
  /// days, preserving the time of day and the matches' relative ordering.
  static int shiftMatchDates(
    CreatedTournament tournament,
    DateTime targetDate,
  ) {
    final games = matches(tournament).toSet();
    final timestamps = [
      for (final match in games) ...[
        if (match.startedAt != null) match.startedAt!,
        if (match.finishedAt != null) match.finishedAt!,
      ],
    ];
    if (timestamps.isEmpty) return 0;
    timestamps.sort();
    final firstLocal = timestamps.first.toLocal();
    final sourceDate = DateTime(
      firstLocal.year,
      firstLocal.month,
      firstLocal.day,
    );
    final sourceDateUtc = DateTime.utc(
      sourceDate.year,
      sourceDate.month,
      sourceDate.day,
    );
    final normalizedTargetUtc = DateTime.utc(
      targetDate.year,
      targetDate.month,
      targetDate.day,
    );
    final dayOffset = normalizedTargetUtc.difference(sourceDateUtc).inDays;
    if (dayOffset == 0) return 0;

    DateTime shift(DateTime timestamp) {
      final local = timestamp.toLocal();
      final shifted = DateTime(
        local.year,
        local.month,
        local.day + dayOffset,
        local.hour,
        local.minute,
        local.second,
        local.millisecond,
        local.microsecond,
      );
      return timestamp.isUtc ? shifted.toUtc() : shifted;
    }

    var changed = 0;
    for (final match in games) {
      final startedAt = match.startedAt;
      final finishedAt = match.finishedAt;
      if (startedAt == null && finishedAt == null) continue;
      if (startedAt != null) match.startedAt = shift(startedAt);
      if (finishedAt != null) match.finishedAt = shift(finishedAt);
      changed++;
    }
    return changed;
  }

  static bool startFromFirstResult(
    CreatedTournament tournament,
    TournamentPlanningParameters parameters, {
    List<GroupMatch>? games,
  }) {
    if (tournament.startedAt != null) return false;
    final firstResult =
        (games ?? matches(tournament))
            .where((match) => match.hasResult && match.finishedAt != null)
            .toList()
          ..sort((a, b) => a.finishedAt!.compareTo(b.finishedAt!));
    if (firstResult.isEmpty) return false;

    final match = firstResult.first;
    final entry = const OrderOfPlayController()
        .entries(tournament)
        .where((item) => identical(item.match, match))
        .firstOrNull;
    final format =
        tournament.leagueMatch?.gameFormat ??
        (entry != null &&
                entry.stageIndex >= 0 &&
                entry.stageIndex < tournament.stages.length
            ? tournament.stages[entry.stageIndex].gameFormat
            : const TournamentGameFormat());
    final matchMinutes = TournamentFormatPlanner(
      parameters: parameters,
    ).estimatedMatchMinutes(format);
    tournament.startedAt = match.finishedAt!.subtract(
      Duration(seconds: (matchMinutes * 60).round()),
    );
    return true;
  }

  /// Called by the application before saving. A saved baseline never moves.
  static void capture(
    CreatedTournament tournament,
    TournamentPlanningParameters parameters, {
    List<GroupMatch>? games,
  }) {
    final scheduledGames = games ?? matches(tournament);
    final starts =
        scheduledGames.map((m) => m.startedAt).whereType<DateTime>().toList()
          ..sort();
    if (tournament.startedAt == null && starts.isNotEmpty) {
      tournament.startedAt = starts.first;
    }
    if (tournament.startedAt == null) return;
    if (tournament.plannedMinutes == null) {
      try {
        if (tournament.leagueMatch != null) {
          final copy = CreatedTournament.fromJson(tournament.toJson());
          for (final g in copy.leagueMatch!.games) {
            g.score(null, null);
            g.runtime = null;
          }
          final schedule = LeagueBoardRuntime(copy).schedule;
          final slots = schedule.planned.isEmpty
              ? 0
              : schedule.planned.last.block + 1;
          final matchMinutes = TournamentFormatPlanner(
            parameters: parameters,
          ).estimatedMatchMinutes(copy.leagueMatch!.gameFormat);
          final boardWait =
              (slots > 0 ? slots - 1 : 0) * parameters.boardIdleMinutes;
          tournament.plannedMinutes = (slots * matchMinutes + boardWait).ceil();
          tournament.plannedMinimumMinutes = tournament.plannedMinutes;
          tournament.plannedMatches = scheduledGames
              .where((m) => m.hasPlayers)
              .length;
          tournament.plannedMatchEndSeconds = [
            for (final entry in schedule.planned)
              (((entry.block + 1) * matchMinutes +
                          entry.block * parameters.boardIdleMinutes) *
                      60)
                  .round(),
          ]..sort();
        } else {
          final estimate = const ConfigurationDurationEstimator().preview(
            tournament.stages,
            tournament.boardCount,
            parameters,
          );
          tournament.plannedMinutes = estimate?.minutes;
          tournament.plannedMinimumMinutes = estimate?.minimumMinutes;
          tournament.plannedMatches = estimate?.totalMatches;
          tournament.plannedMatchEndSeconds = estimate?.matchEndSeconds ?? [];
        }
      } catch (_) {
        /* Incomplete legacy configurations have no planning baseline. */
      }
    }
    final complete =
        tournament.leagueMatch?.complete ??
        (tournament.stages.isNotEmpty &&
            tournament.runStages.length == tournament.stages.length &&
            scheduledGames.isNotEmpty &&
            scheduledGames.every((m) => m.isResolved));
    if (tournament.reopenedForCorrections) {
      tournament.finishedAt = null;
      return;
    }
    if (!complete) {
      tournament.finishedAt = null;
      return;
    }
    final ends =
        scheduledGames.map((m) => m.finishedAt).whereType<DateTime>().toList()
          ..sort();
    tournament.finishedAt ??= ends.isEmpty ? DateTime.now() : ends.last;
  }

  static TimingSnapshot snapshot(CreatedTournament tournament, DateTime now) {
    final games = matches(
      tournament,
    ).where((m) => m.hasPlayers && !m.isAnnulled).toList();
    final measured = games
        .where(
          (m) =>
              m.hasResult &&
              m.startedAt != null &&
              m.finishedAt != null &&
              !m.finishedAt!.isBefore(m.startedAt!),
        )
        .toList();
    final durations =
        measured
            .map((m) => m.finishedAt!.difference(m.startedAt!).inSeconds)
            .toList()
          ..sort();
    int pausedSeconds = tournament.totalPausedSeconds;
    if (tournament.pausedAt != null && tournament.finishedAt == null) {
      pausedSeconds += now.difference(tournament.pausedAt!).inSeconds;
    }
    final rawElapsed = tournament.startedAt == null
        ? Duration.zero
        : (tournament.finishedAt ?? now).difference(tournament.startedAt!);
    final elapsed = Duration(
      seconds: max(0, rawElapsed.inSeconds - pausedSeconds),
    );
    final completed = games.where((m) => m.hasResult).length;
    final planned = tournament.plannedMinutes;
    final total = tournament.plannedMatches;
    final forecast =
        tournament.finishedAt ??
        (planned != null && tournament.startedAt != null
            ? tournament.startedAt!.add(Duration(minutes: planned))
            : null);
    int? expectedCompleted;
    if (planned != null &&
        total != null &&
        total > 0 &&
        tournament.startedAt != null) {
      final seconds = max(0, elapsed.inSeconds);
      expectedCompleted = tournament.plannedMatchEndSeconds.isNotEmpty
          ? tournament.plannedMatchEndSeconds
                .where((end) => end <= seconds)
                .length
          : planned > 0
          ? (seconds * total / (planned * 60)).floor().clamp(0, total)
          : total;
    }
    return TimingSnapshot(
      elapsed.isNegative ? Duration.zero : elapsed,
      durations,
      completed,
      games.where((m) => m.hasResult).length - durations.length,
      forecast,
      expectedCompleted,
    );
  }

  static void togglePause(CreatedTournament tournament) {
    if (tournament.startedAt == null || tournament.finishedAt != null) return;
    final now = DateTime.now();
    if (tournament.pausedAt != null) {
      tournament.totalPausedSeconds += now
          .difference(tournament.pausedAt!)
          .inSeconds;
      tournament.pausedAt = null;
    } else {
      tournament.pausedAt = now;
    }
  }

  static void resetClock(CreatedTournament tournament, DateTime now) {
    tournament
      ..startedAt = now
      ..finishedAt = null
      ..pausedAt = null
      ..totalPausedSeconds = 0;
  }

  static TournamentDurationSummary? durationSummary(
    CreatedTournament tournament,
  ) {
    if (tournament.startedAt == null) return null;
    final games = matches(tournament);
    final playedGames = games
        .where((m) => m.hasResult && !m.isAnnulled)
        .toList();
    final playedCount = playedGames.length;

    DateTime? end = tournament.finishedAt;
    if (end == null) {
      final last = tournament.runStages.length - 1;
      final complete =
          last >= 0 && tournament.completedStageIndexes.contains(last);
      if (complete) {
        final ends =
            playedGames.map((m) => m.finishedAt).whereType<DateTime>().toList()
              ..sort();
        end = ends.isNotEmpty ? ends.last : tournament.updatedAt;
      }
    }
    final referenceEnd = end ?? DateTime.now();
    int pausedSeconds = tournament.totalPausedSeconds;
    if (tournament.pausedAt != null && end == null) {
      pausedSeconds += DateTime.now()
          .difference(tournament.pausedAt!)
          .inSeconds;
    }
    final rawSeconds = referenceEnd.difference(tournament.startedAt!).inSeconds;
    final totalDuration = Duration(seconds: max(0, rawSeconds - pausedSeconds));

    final measured = playedGames
        .where(
          (m) =>
              m.startedAt != null &&
              m.finishedAt != null &&
              !m.finishedAt!.isBefore(m.startedAt!),
        )
        .toList();
    Duration? avgDuration;
    if (measured.isNotEmpty) {
      final totalMatchSecs = measured.fold<int>(
        0,
        (sum, m) => sum + m.finishedAt!.difference(m.startedAt!).inSeconds,
      );
      avgDuration = Duration(
        seconds: (totalMatchSecs / measured.length).round(),
      );
    } else if (playedCount > 0 && totalDuration.inSeconds > 0) {
      avgDuration = Duration(
        seconds: (totalDuration.inSeconds / playedCount).round(),
      );
    }

    return TournamentDurationSummary(
      totalDuration: totalDuration,
      playedMatches: playedCount,
      averageMatchDuration: avgDuration,
    );
  }

  static TournamentActivitySummary? activitySummary(
    CreatedTournament tournament,
  ) {
    final measured = matches(tournament)
        .where(
          (match) =>
              match.hasResult &&
              !match.isAnnulled &&
              match.startedAt != null &&
              match.finishedAt != null &&
              !match.finishedAt!.isBefore(match.startedAt!),
        )
        .toList();
    if (measured.isEmpty) return null;

    final activeSeconds = measured.fold<int>(
      0,
      (sum, match) =>
          sum + match.finishedAt!.difference(match.startedAt!).inSeconds,
    );
    final byBoard = <int, List<GroupMatch>>{};
    for (final match in measured) {
      final board = match.boardNumber;
      if (board != null) byBoard.putIfAbsent(board, () => []).add(match);
    }

    var idleSeconds = 0;
    var idleTransitions = 0;
    for (final boardMatches in byBoard.values) {
      boardMatches.sort((a, b) => a.startedAt!.compareTo(b.startedAt!));
      for (var index = 1; index < boardMatches.length; index++) {
        final previous = boardMatches[index - 1];
        final next = boardMatches[index];
        final idle = next.startedAt!.difference(previous.finishedAt!);
        idleSeconds += max(0, idle.inSeconds);
        idleTransitions++;
      }
    }

    final formatsByMatch = <GroupMatch, TournamentGameFormat>{};
    final league = tournament.leagueMatch;
    if (league != null) {
      for (final match in measured) {
        formatsByMatch[match] = league.gameFormat;
      }
    } else {
      for (final entry in const OrderOfPlayController().entries(tournament)) {
        if (entry.stageIndex >= 0 &&
            entry.stageIndex < tournament.stages.length) {
          formatsByMatch[entry.match] =
              tournament.stages[entry.stageIndex].gameFormat;
        }
      }
    }

    final observations = <String, _FormatTimingObservation>{};
    for (final match in measured) {
      final format = formatsByMatch[match];
      final legs = (match.homeLegs ?? 0) + (match.awayLegs ?? 0);
      if (format == null || !match.countsForStatistics || legs <= 0) continue;
      final key =
          '${format.gameType}:${format.x01Score}:${format.checkoutType}:'
          '${format.doubleIn}:${format.bestOfLegs}';
      final observation = observations.putIfAbsent(
        key,
        () => _FormatTimingObservation(format),
      );
      observation.matches++;
      observation.legs += legs;
      observation.activeSeconds += match.finishedAt!
          .difference(match.startedAt!)
          .inSeconds;
    }

    return TournamentActivitySummary(
      activeBoardTime: Duration(seconds: activeSeconds),
      measuredMatches: measured.length,
      boardTransitions: idleTransitions,
      averageBoardIdle: idleTransitions == 0
          ? null
          : Duration(seconds: (idleSeconds / idleTransitions).round()),
      formatObservations: [
        for (final observation in observations.values)
          TournamentFormatTimingObservation(
            format: observation.format,
            matches: observation.matches,
            legs: observation.legs,
            activeBoardTime: Duration(seconds: observation.activeSeconds),
          ),
      ],
    );
  }
}

class TournamentDurationSummary {
  const TournamentDurationSummary({
    required this.totalDuration,
    required this.playedMatches,
    required this.averageMatchDuration,
  });

  final Duration totalDuration;
  final int playedMatches;
  final Duration? averageMatchDuration;
}

class TournamentActivitySummary {
  const TournamentActivitySummary({
    required this.activeBoardTime,
    required this.measuredMatches,
    required this.boardTransitions,
    required this.averageBoardIdle,
    required this.formatObservations,
  });

  final Duration activeBoardTime;
  final int measuredMatches;
  final int boardTransitions;
  final Duration? averageBoardIdle;
  final List<TournamentFormatTimingObservation> formatObservations;
}

class TournamentFormatTimingObservation {
  const TournamentFormatTimingObservation({
    required this.format,
    required this.matches,
    required this.legs,
    required this.activeBoardTime,
  });

  final TournamentGameFormat format;
  final int matches;
  final int legs;
  final Duration activeBoardTime;

  double get minutesPerLeg =>
      legs == 0 ? 0 : activeBoardTime.inSeconds / 60 / legs;
}

class _FormatTimingObservation {
  _FormatTimingObservation(this.format);

  final TournamentGameFormat format;
  int matches = 0;
  int legs = 0;
  int activeSeconds = 0;
}

class TimingSnapshot {
  const TimingSnapshot(
    this.elapsed,
    this.matchSeconds,
    this.completed,
    this.unmeasured,
    this.forecast,
    this.expectedCompleted,
  );
  final Duration elapsed;
  final List<int> matchSeconds;
  final int completed, unmeasured;
  final int? expectedCompleted;
  final DateTime? forecast;
  double? get averageSeconds => matchSeconds.isEmpty
      ? null
      : matchSeconds.reduce((a, b) => a + b) / matchSeconds.length;
}
