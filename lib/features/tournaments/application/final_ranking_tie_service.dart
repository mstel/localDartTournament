import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../domain/engines/general_tie_resolution_engine.dart';
import '../domain/engines/group_standings_engine.dart';
import '../domain/qualification_decision_record.dart';
import '../domain/tournament_models.dart';

/// Resolves shared final knockout placements before a tournament is completed.
class FinalRankingTieService {
  const FinalRankingTieService();

  static const deciderLabel = 'Allgemeines Stechen · Endplatz';

  static String fingerprint(TournamentRunStage stage) {
    final stageJson = switch (stage) {
      GroupTournamentRunStage groupStage => groupStage.toJson(),
      KnockoutTournamentRunStage knockoutStage => knockoutStage.toJson(),
      _ => const <String, dynamic>{},
    };
    return sha256.convert(utf8.encode(jsonEncode(stageJson))).toString();
  }

  static List<String> resolvedOrderFor(
    CreatedTournament tournament,
    int stageIndex,
    TournamentRunStage stage,
  ) {
    final fp = fingerprint(stage);
    for (
      var index = tournament.qualificationDecisionLog.length - 1;
      index >= 0;
      index--
    ) {
      final record = tournament.qualificationDecisionLog[index];
      if (record.stageIndex == stageIndex &&
          record.action == 'general_final_rank' &&
          record.sourceFingerprint == fp) {
        return record.resolvedOrder;
      }
    }
    return const [];
  }

  static List<List<TournamentPlayer>> unresolvedTies(
    CreatedTournament tournament,
    int stageIndex,
    KnockoutTournamentRunStage stage,
  ) {
    final tieResolution = knockoutRankingTies(stage, const <TournamentPlayer>[]);
    final order = resolvedOrderFor(tournament, stageIndex, stage);
    return tieResolution.unresolved
        .where(
          (tie) => !tie.every((player) => order.contains(player.tournamentIdentity)),
        )
        .toList();
  }

  static ({
    List<TournamentPlayer> ranking,
    List<List<TournamentPlayer>> unresolved,
  })
  knockoutRankingTies(
    KnockoutTournamentRunStage stage,
    List<TournamentPlayer> baseRanking,
  ) {
    if (stage.isKratzer) {
      final groups = <int, List<TournamentPlayer>>{};
      for (final player in stage.participants) {
        groups
            .putIfAbsent(stage.livesRemainingFor(player), () => [])
            .add(player);
      }
      return (
        ranking: baseRanking,
        unresolved: groups.values.where((group) => group.length > 1).toList(),
      );
    }

    final losses = <String, int>{};
    final lastRound = <String, int>{};
    final playersById = <String, TournamentPlayer>{};
    for (final match in stage.rounds.expand((round) => round)) {
      if (!match.hasResult) continue;
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home != null) playersById[home.tournamentIdentity] = home;
      if (away != null) playersById[away.tournamentIdentity] = away;
      final winner = match.winner;
      final loser = match.loser;
      if (winner != null) lastRound[winner.tournamentIdentity] = match.round;
      if (loser != null) {
        final id = loser.tournamentIdentity;
        losses[id] = (losses[id] ?? 0) + 1;
        lastRound[id] = match.round;
      }
    }

    final finalMatch =
        stage.rounds.isNotEmpty &&
            stage.rounds.last.length == 1 &&
            stage.rounds.last.single.hasResult
        ? stage.rounds.last.single
        : null;
    final decidedByPlacement = stage.placementMatches
        .where((match) => match.isResolved && match.placementRank != null)
        .expand(
          (match) => [
            if (match.homePlayer != null) match.homePlayer!,
            if (match.awayPlayer != null) match.awayPlayer!,
          ],
        )
        .map((player) => player.tournamentIdentity)
        .toSet();
    final finalists = {
      if (finalMatch?.homePlayer != null)
        finalMatch!.homePlayer!.tournamentIdentity,
      if (finalMatch?.awayPlayer != null)
        finalMatch!.awayPlayer!.tournamentIdentity,
    };
    final cohorts = <String, List<TournamentPlayer>>{};
    for (final entry in playersById.entries) {
      final id = entry.key;
      if (finalists.contains(id) ||
          decidedByPlacement.contains(id) ||
          (losses[id] ?? 0) < stage.eliminationLossLimit) {
        continue;
      }
      final key = '${losses[id]}|${lastRound[id] ?? 0}';
      cohorts.putIfAbsent(key, () => []).add(entry.value);
    }

    final ranking = List<TournamentPlayer>.of(baseRanking);
    final unresolved = <List<TournamentPlayer>>[];
    for (final cohort in cohorts.values.where((group) => group.length > 1)) {
      final deciderResults = finalRankingDeciderResults(stage, cohort);
      if (deciderResults.isEmpty) {
        unresolved.add(cohort);
        continue;
      }
      final ordered = [...cohort]
        ..sort((a, b) {
          final aStats = deciderResults[a.tournamentIdentity]!;
          final bStats = deciderResults[b.tournamentIdentity]!;
          final points = bStats.$1.compareTo(aStats.$1);
          if (points != 0) return points;
          final legDifference = bStats.$2.compareTo(aStats.$2);
          if (legDifference != 0) return legDifference;
          final legsFor = bStats.$3.compareTo(aStats.$3);
          if (legsFor != 0) return legsFor;
          return a.name.compareTo(b.name);
        });
      var start = 0;
      while (start < ordered.length) {
        var end = start + 1;
        while (end < ordered.length &&
            deciderResults[ordered[start].tournamentIdentity] ==
                deciderResults[ordered[end].tournamentIdentity]) {
          end++;
        }
        if (end - start > 1) unresolved.add(ordered.sublist(start, end));
        start = end;
      }
      replaceRankingPositions(ranking, cohort, ordered);
    }
    return (ranking: ranking, unresolved: unresolved);
  }

  static Map<String, (int, int, int)> finalRankingDeciderResults(
    KnockoutTournamentRunStage stage,
    List<TournamentPlayer> participants,
  ) {
    final ids = participants.map((player) => player.tournamentIdentity).toSet();
    final points = <String, int>{for (final id in ids) id: 0};
    final legsFor = <String, int>{for (final id in ids) id: 0};
    final legsAgainst = <String, int>{for (final id in ids) id: 0};
    var hasMatches = false;
    for (final match in stage.placementMatches.where(
      (match) => match.isDecider && match.label == deciderLabel,
    )) {
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home == null ||
          away == null ||
          !ids.contains(home.tournamentIdentity) ||
          !ids.contains(away.tournamentIdentity)) {
        continue;
      }
      hasMatches = true;
      if (!match.hasResult) return const {};
      final homeId = home.tournamentIdentity;
      final awayId = away.tournamentIdentity;
      final homeLegs = match.homeLegs ?? 0;
      final awayLegs = match.awayLegs ?? 0;
      legsFor[homeId] = legsFor[homeId]! + homeLegs;
      legsAgainst[homeId] = legsAgainst[homeId]! + awayLegs;
      legsFor[awayId] = legsFor[awayId]! + awayLegs;
      legsAgainst[awayId] = legsAgainst[awayId]! + homeLegs;
      if (match.winner == home) {
        points[homeId] = points[homeId]! + 3;
      } else if (match.winner == away) {
        points[awayId] = points[awayId]! + 3;
      } else {
        points[homeId] = points[homeId]! + 1;
        points[awayId] = points[awayId]! + 1;
      }
    }
    if (!hasMatches) return const {};
    for (var first = 0; first < participants.length; first++) {
      for (var second = first + 1; second < participants.length; second++) {
        final a = participants[first];
        final b = participants[second];
        if (!stage.placementMatches.any(
          (match) =>
              match.isDecider &&
              match.label == deciderLabel &&
              ((match.homePlayer == a && match.awayPlayer == b) ||
                  (match.homePlayer == b && match.awayPlayer == a)) &&
              match.hasResult,
        )) {
          return const {};
        }
      }
    }
    return {
      for (final id in ids)
        id: (points[id]!, legsFor[id]! - legsAgainst[id]!, legsFor[id]!),
    };
  }

  static void replaceRankingPositions(
    List<TournamentPlayer> ranking,
    List<TournamentPlayer> cohort,
    List<TournamentPlayer> ordered,
  ) {
    final ids = cohort.map((player) => player.tournamentIdentity).toSet();
    final positions = [
      for (var index = 0; index < ranking.length; index++)
        if (ids.contains(ranking[index].tournamentIdentity)) index,
    ];
    for (
      var index = 0;
      index < positions.length && index < ordered.length;
      index++
    ) {
      ranking[positions[index]] = ordered[index];
    }
  }

  static List<TournamentPlayer> applyFinalRankingOrder(
    List<TournamentPlayer> ranking,
    List<List<TournamentPlayer>> ties,
    List<String> resolvedOrder,
  ) {
    final ordered = [...ranking];
    for (final tie in ties) {
      final tieIds = tie.map((player) => player.tournamentIdentity).toSet();
      if (!tieIds.every(resolvedOrder.contains)) continue;
      final tieOrder = [
        for (final id in resolvedOrder)
          for (final player in tie)
            if (player.tournamentIdentity == id) player,
      ];
      replaceRankingPositions(ordered, tie, tieOrder);
    }
    return ordered;
  }

  static GroupTournamentRunStage? precedingGroupStage(
    CreatedTournament tournament,
    int stageIndex,
  ) {
    for (var i = stageIndex - 1; i >= 0; i--) {
      final stage = tournament.runStages[i];
      if (stage is GroupTournamentRunStage) return stage;
    }
    return null;
  }

  /// Orders tied players by their performance in the preceding group stage
  /// using the selected criterion (or all active tie-breakers).
  static List<String> orderByPrecedingGroupStage({
    required CreatedTournament tournament,
    required GroupTournamentRunStage groupStage,
    required List<TournamentPlayer> participants,
    List<String>? customTieBreakers,
  }) {
    final ids = participants.map((p) => p.tournamentIdentity).toSet();
    final rowsById = <String, PlayerStanding>{};
    final groupRankById = <String, int>{};
    const engine = GroupStandingsEngine();
    final tieBreakers = customTieBreakers ?? groupStage.tieBreakers;
    for (final group in groupStage.groups) {
      final standings = engine.calculate(
        group,
        tieBreakers,
        tournament: tournament,
      );
      for (var i = 0; i < standings.length; i++) {
        final standing = standings[i];
        final id = standing.player.tournamentIdentity;
        if (ids.contains(id)) {
          rowsById[id] = standing;
          groupRankById[id] = i;
        }
      }
    }

    final sorted = List<TournamentPlayer>.of(participants)
      ..sort((a, b) {
        final sa = rowsById[a.tournamentIdentity];
        final sb = rowsById[b.tournamentIdentity];
        if (sa == null && sb == null) return a.name.compareTo(b.name);
        if (sa == null) return 1;
        if (sb == null) return -1;
        for (final rule in tieBreakers) {
          final cmp = switch (rule) {
            'match_points' => sb.points.compareTo(sa.points),
            'leg_difference' => sb.legDifference.compareTo(sa.legDifference),
            'legs_won' => sb.legsFor.compareTo(sa.legsFor),
            'buchholz' => sb.buchholz.compareTo(sa.buchholz),
            'median_buchholz' => sb.medianBuchholz.compareTo(sa.medianBuchholz),
            'elo' => (sb.eloRating ?? -1).compareTo(sa.eloRating ?? -1),
            'direct_comparison' => _directComparison(groupStage, a, b),
            _ => 0,
          };
          if (cmp != 0) return cmp;
        }
        final rankCmp = (groupRankById[a.tournamentIdentity] ?? 999)
            .compareTo(groupRankById[b.tournamentIdentity] ?? 999);
        if (rankCmp != 0) return rankCmp;
        return a.name.compareTo(b.name);
      });
    return sorted.map((p) => p.tournamentIdentity).toList();
  }

  static int _directComparison(
    GroupTournamentRunStage groupStage,
    TournamentPlayer a,
    TournamentPlayer b,
  ) {
    var aWins = 0;
    var bWins = 0;
    for (final group in groupStage.groups) {
      for (final match in group.matches) {
        if (!match.hasResult || match.withdrawalIgnored) continue;
        final isPair =
            (match.homePlayer == a && match.awayPlayer == b) ||
            (match.homePlayer == b && match.awayPlayer == a);
        if (!isPair) continue;
        if (match.winner == a) aWins++;
        if (match.winner == b) bWins++;
      }
    }
    return bWins.compareTo(aWins);
  }

  static List<String> randomOrder(List<TournamentPlayer> participants, int seed) {
    return const GeneralTieResolutionEngine()
        .randomOrder(
          candidates: participants,
          seed: seed,
          identity: (p) => p.tournamentIdentity,
        )
        .map((p) => p.tournamentIdentity)
        .toList();
  }

  static void recordDecision({
    required CreatedTournament tournament,
    required int stageIndex,
    required KnockoutTournamentRunStage stage,
    required List<TournamentPlayer> participants,
    required List<String> orderedIds,
    required String reason,
    int? seed,
  }) {
    final participantIds = participants.map((p) => p.tournamentIdentity).toSet();
    final currentOrder = resolvedOrderFor(tournament, stageIndex, stage);
    final mergedOrder = [
      ...currentOrder.where((id) => !participantIds.contains(id)),
      ...orderedIds,
    ];
    tournament.qualificationDecisionLog.removeWhere(
      (record) =>
          record.stageIndex == stageIndex &&
          record.action == 'general_final_rank',
    );
    tournament.qualificationDecisionLog.add(
      QualificationDecisionRecord(
        id: 'final-rank-${DateTime.now().toUtc().microsecondsSinceEpoch}',
        createdAt: DateTime.now().toUtc(),
        stageIndex: stageIndex,
        stageName: stage.name,
        action: 'general_final_rank',
        reason: reason,
        tieBreakers: const [],
        participants: [
          for (final player in participants)
            QualificationDecisionParticipant(
              playerId: player.tournamentIdentity,
              playerName: player.name,
              groupName: '',
              place: 0,
              activeValues: const {},
            ),
        ],
        sourceFingerprint: fingerprint(stage),
        seed: seed,
        resolvedOrder: mergedOrder,
      ),
    );
  }

  static void scheduleDecider({
    required CreatedTournament tournament,
    required KnockoutTournamentRunStage stage,
    required List<TournamentPlayer> participants,
  }) {
    for (var first = 0; first < participants.length; first++) {
      for (var second = first + 1; second < participants.length; second++) {
        final home = participants[first];
        final away = participants[second];
        final alreadyExists = stage.placementMatches.any(
          (match) =>
              match.isDecider &&
              match.label == deciderLabel &&
              ((match.homePlayer == home && match.awayPlayer == away) ||
                  (match.homePlayer == away && match.awayPlayer == home)),
        );
        if (alreadyExists) continue;
        stage.placementMatches.add(
          GroupMatch(
            homePlayer: home,
            awayPlayer: away,
            round: 100 + stage.rounds.length,
            label: deciderLabel,
            isDecider: true,
          ),
        );
      }
    }
    tournament.addActivity(
      'tie_break_scheduled',
      'Stechen um die Endplatzierung für '
          '${participants.map((p) => p.name).join(', ')} angesetzt.',
    );
  }

  static int nextRandomSeed() => Random.secure().nextInt(0x7fffffff) + 1;
}
