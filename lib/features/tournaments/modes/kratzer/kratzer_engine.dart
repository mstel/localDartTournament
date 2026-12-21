import '../../domain/tournament_models.dart';
import '../../domain/engines/tournament_resource_limits.dart';

class KratzerRoundAssignment {
  const KratzerRoundAssignment({
    required this.players,
    required this.scratchEligiblePlayers,
    required this.boardNumber,
  });

  final List<TournamentPlayer> players;
  final List<TournamentPlayer> scratchEligiblePlayers;
  final int boardNumber;
}

class KratzerRoundAdvancePlan {
  const KratzerRoundAdvancePlan({
    required this.latestMatches,
    required this.continuations,
    required this.hasEliminatedGroup,
    required this.shouldPairNewGroups,
  });

  final List<GroupMatch> latestMatches;
  final List<GroupMatch> continuations;
  final bool hasEliminatedGroup;
  final bool shouldPairNewGroups;
}

class KratzerDurationEstimate {
  const KratzerDurationEstimate({
    required this.games,
    required this.rounds,
    required this.minutes,
  });

  final int games;
  final int rounds;
  final int minutes;
}

class KratzerProgressEstimate {
  const KratzerProgressEstimate({
    required this.completedGames,
    required this.minimumTotalGames,
    required this.maximumTotalGames,
  });

  final int completedGames;
  final int minimumTotalGames;
  final int maximumTotalGames;
}

class KratzerEngine {
  const KratzerEngine();

  static const maximumParticipants =
      TournamentResourceLimits.maximumParticipants;
  static const maximumMatchesPerPhase =
      TournamentResourceLimits.maximumMatchesPerPhase;

  static void ensureParticipantCapacity(int participantCount) {
    if (participantCount > maximumParticipants) {
      throw ArgumentError.value(
        participantCount,
        'participantCount',
        'Ein Kratzer-Turnier darf höchstens $maximumParticipants '
            'Teilnehmer enthalten.',
      );
    }
  }

  static void ensureMatchCapacity(int existingMatches, int additionalMatches) {
    if (existingMatches + additionalMatches > maximumMatchesPerPhase) {
      throw ArgumentError.value(
        existingMatches + additionalMatches,
        'matchCount',
        'Eine Kratzer-Phase darf höchstens $maximumMatchesPerPhase '
            'Begegnungen enthalten.',
      );
    }
  }

  void resetMatchResult(GroupMatch match) {
    if (!match.isKratzer) return;
    match
      ..scratchedPlayer = null
      ..kratzerLifeChanges = []
      ..kratzerBonusLives = []
      ..manualScratchAdjustment = 0;
  }

  KratzerRoundAdvancePlan planGroupAdvance({
    required Iterable<GroupMatch> matchHistory,
    required Set<TournamentPlayer> activePlayers,
    required int nextRound,
  }) {
    final latestByBoard = <int, GroupMatch>{};
    for (final match in matchHistory) {
      final board = match.boardNumber;
      if (match.isKratzer &&
          board != null &&
          match.scratchEligiblePlayers.length >= 2) {
        latestByBoard[board] = match;
      }
    }
    if (latestByBoard.isEmpty) {
      return const KratzerRoundAdvancePlan(
        latestMatches: [],
        continuations: [],
        hasEliminatedGroup: false,
        shouldPairNewGroups: true,
      );
    }

    final continuations = <GroupMatch>[];
    var pendingGroup = false;
    var hasEliminatedGroup = false;
    for (final entry in latestByBoard.entries) {
      final match = entry.value;
      if (!match.isResolved) {
        pendingGroup = true;
        continue;
      }
      final groupReachedElimination = match.scratchEligiblePlayers.any(
        (player) => !activePlayers.contains(player),
      );
      if (groupReachedElimination) {
        hasEliminatedGroup = true;
        continue;
      }

      pendingGroup = true;
      continuations.add(
        GroupMatch(
          players: List.of(match.players),
          scratchEligiblePlayers: List.of(match.scratchEligiblePlayers),
          isKratzer: true,
          round: nextRound,
          boardNumber: entry.key,
        ),
      );
    }
    return KratzerRoundAdvancePlan(
      latestMatches: latestByBoard.values.toList(),
      continuations: continuations,
      hasEliminatedGroup: hasEliminatedGroup,
      shouldPairNewGroups: !pendingGroup && continuations.isEmpty,
    );
  }

  KratzerProgressEstimate estimateProgress({
    required KnockoutTournamentRunStage stage,
    required int boards,
    List<TournamentPlayer>? fallbackParticipants,
  }) {
    final participants = stage.participants.isNotEmpty
        ? stage.participants
        : fallbackParticipants ?? const <TournamentPlayer>[];
    final completedGames = stage.matches
        .where((match) => match.hasResult && match.manualScratchAdjustment == 0)
        .length;
    final remainingLives = [
      for (final player in participants)
        if (stage.livesRemainingFor(player) > 0)
          stage.livesRemainingFor(player),
    ];
    final minimumRemainingGames = remainingLives.length <= 1
        ? 0
        : remainingLives.fold<int>(0, (sum, lives) => sum + lives) -
              remainingLives.reduce(
                (left, right) => left > right ? left : right,
              );
    final minimumTotalGames = completedGames + minimumRemainingGames;
    final projectedGames = estimatedGameCount(
      playerCount: participants.length,
      lives: stage.eliminationLossLimit,
      boards: boards,
      playersPerBoard: stage.kratzerPlayersPerBoard,
      preferSameScratchCount: stage.kratzerPreferSameScratchCount,
      playUntilElimination: stage.kratzerPlayUntilElimination,
    );
    final startingScratches = participants.fold<int>(
      0,
      (sum, player) => sum + player.kratzerStartingScratches,
    );
    final bonusLives = participants.fold<int>(
      0,
      (sum, player) => sum + stage.bonusLivesFor(player),
    );
    final appliedLifeChanges = stage.matches.fold<int>(0, (total, match) {
      if (match.manualScratchAdjustment != 0) {
        return total +
            match.manualScratchAdjustment * match.scratchEligiblePlayers.length;
      }
      if (match.kratzerLifeChanges.isNotEmpty) {
        return total +
            match.kratzerLifeChanges.fold<int>(
              0,
              (sum, change) => sum + change.amount,
            ) -
            1;
      }
      return total;
    });
    final adjustedProjection =
        projectedGames - startingScratches - appliedLifeChanges + bonusLives;
    final maximumTotalGames = remainingLives.length <= 1
        ? completedGames
        : [
            minimumTotalGames,
            adjustedProjection,
          ].reduce((left, right) => left > right ? left : right);

    return KratzerProgressEstimate(
      completedGames: completedGames,
      minimumTotalGames: minimumTotalGames,
      maximumTotalGames: maximumTotalGames,
    );
  }

  List<KratzerRoundAssignment> assignRound({
    required List<TournamentPlayer> players,
    List<TournamentPlayer> eliminatedFillers = const [],
    required List<int> availableBoards,
    required int round,
    int? playersPerBoard,
    bool preferSameScratchCount = false,
    bool avoidRepeatedEncounters = true,
    Iterable<GroupMatch> completedMatches = const [],
  }) {
    ensureParticipantCapacity(players.length);
    if (playersPerBoard != null &&
        (playersPerBoard < 2 || playersPerBoard > 6)) {
      throw ArgumentError.value(playersPerBoard, 'playersPerBoard');
    }
    if (players.length < 2 || availableBoards.isEmpty) return const [];
    final boardCount = availableBoards.length;
    final orderedPlayers = _rotate(players, round % players.length);
    final groupSizes = <int>[];
    if (playersPerBoard == null) {
      final participatingCount = players.length
          .clamp(0, boardCount * 6)
          .toInt();
      final groupCount = (participatingCount ~/ 2).clamp(0, boardCount).toInt();
      if (groupCount == 0) return const [];
      final baseSize = participatingCount ~/ groupCount;
      final largerGroupCount = participatingCount % groupCount;
      for (var index = 0; index < groupCount; index++) {
        groupSizes.add(baseSize + (index < largerGroupCount ? 1 : 0));
      }
    } else {
      final fullGroups = players.length ~/ playersPerBoard;
      final remainder = players.length % playersPerBoard;
      final groupCount = (fullGroups + (remainder >= 2 ? 1 : 0))
          .clamp(0, boardCount)
          .toInt();
      if (groupCount == 0) return const [];
      for (var index = 0; index < groupCount; index++) {
        groupSizes.add(index < fullGroups ? playersPerBoard : remainder);
      }
    }

    final playingPlayerCount = groupSizes.fold<int>(
      0,
      (sum, size) => sum + size,
    );
    final matchPlayers = orderedPlayers.take(playingPlayerCount).toList();
    final scratches = scratchCounts(completedMatches);
    for (final player in orderedPlayers) {
      scratches.putIfAbsent(player, () => player.kratzerStartingScratches);
    }
    final rotationOrder = {
      for (var index = 0; index < orderedPlayers.length; index++)
        orderedPlayers[index]: index,
    };
    final gamesPlayed = {for (final player in orderedPlayers) player: 0};
    final pairCounts = <TournamentPlayer, Map<TournamentPlayer, int>>{};
    for (final match in completedMatches) {
      if (match.manualScratchAdjustment != 0) continue;
      final participants = match.scratchEligiblePlayers
          .where(gamesPlayed.containsKey)
          .toList();
      for (final player in participants) {
        gamesPlayed.update(player, (count) => count + 1);
      }
      for (var left = 0; left < participants.length; left++) {
        for (var right = left + 1; right < participants.length; right++) {
          pairCounts
              .putIfAbsent(participants[left], () => {})
              .update(
                participants[right],
                (count) => count + 1,
                ifAbsent: () => 1,
              );
          pairCounts
              .putIfAbsent(participants[right], () => {})
              .update(
                participants[left],
                (count) => count + 1,
                ifAbsent: () => 1,
              );
        }
      }
    }

    if (preferSameScratchCount || avoidRepeatedEncounters) {
      matchPlayers.sort((a, b) {
        if (preferSameScratchCount) {
          final scratchCompare = (scratches[a] ?? 0).compareTo(
            scratches[b] ?? 0,
          );
          if (scratchCompare != 0) return scratchCompare;
        }
        final gamesCompare = gamesPlayed[a]!.compareTo(gamesPlayed[b]!);
        return gamesCompare != 0
            ? gamesCompare
            : rotationOrder[a]!.compareTo(rotationOrder[b]!);
      });
      final remaining = matchPlayers.toList();
      final arranged = <TournamentPlayer>[];
      for (final size in groupSizes) {
        if (remaining.isEmpty) break;
        final group = <TournamentPlayer>[remaining.removeAt(0)];
        while (group.length < size && remaining.isNotEmpty) {
          var bestIndex = 0;
          var bestSpread = 1 << 30;
          var bestRepeats = 1 << 30;
          var bestDistance = 1 << 30;
          for (var index = 0; index < remaining.length; index++) {
            final candidate = remaining[index];
            final levels = [
              ...group.map((member) => scratches[member] ?? 0),
              scratches[candidate] ?? 0,
            ];
            final spread =
                levels.reduce((left, right) => left > right ? left : right) -
                levels.reduce((left, right) => left < right ? left : right);
            final repeats = group.fold<int>(
              0,
              (total, member) => total + (pairCounts[member]?[candidate] ?? 0),
            );
            final distance = group.fold<int>(
              0,
              (total, member) =>
                  total +
                  ((scratches[member] ?? 0) - (scratches[candidate] ?? 0))
                      .abs(),
            );
            final isBetter = preferSameScratchCount
                ? spread < bestSpread ||
                      (spread == bestSpread &&
                          ((avoidRepeatedEncounters && repeats < bestRepeats) ||
                              ((!avoidRepeatedEncounters ||
                                      repeats == bestRepeats) &&
                                  distance < bestDistance)))
                : (avoidRepeatedEncounters && repeats < bestRepeats) ||
                      ((!avoidRepeatedEncounters || repeats == bestRepeats) &&
                          distance < bestDistance);
            if (isBetter) {
              bestIndex = index;
              bestSpread = spread;
              bestRepeats = repeats;
              bestDistance = distance;
            }
          }
          group.add(remaining.removeAt(bestIndex));
        }
        arranged.addAll(group);
      }
      matchPlayers
        ..clear()
        ..addAll(arranged);
    }

    if (matchPlayers.length < 2) return const [];
    final groups = <KratzerRoundAssignment>[];
    var playerIndex = 0;
    for (var index = 0; index < groupSizes.length; index++) {
      final size = groupSizes[index];
      final groupPlayers = matchPlayers.skip(playerIndex).take(size).toList();
      groups.add(
        KratzerRoundAssignment(
          players: List.unmodifiable(groupPlayers),
          scratchEligiblePlayers: List.unmodifiable(groupPlayers),
          boardNumber: availableBoards[index],
        ),
      );
      playerIndex += size;
    }
    return List.unmodifiable(groups);
  }

  List<TournamentPlayer> activePlayers({
    required List<TournamentPlayer> players,
    required Iterable<GroupMatch> completedMatches,
    required int lives,
  }) {
    final scratches = scratchCounts(completedMatches);
    return [
      for (final player in players)
        if ((scratches[player] ?? player.kratzerStartingScratches) < lives)
          player,
    ];
  }

  Map<TournamentPlayer, int> scratchCounts(
    Iterable<GroupMatch> completedMatches,
  ) {
    final scratches = <TournamentPlayer, int>{};
    for (final match in completedMatches) {
      for (final player in match.players) {
        scratches.putIfAbsent(player, () => player.kratzerStartingScratches);
      }
      if (match.kratzerLifeChanges.isNotEmpty) {
        for (final change in match.kratzerLifeChanges) {
          scratches.update(
            change.player,
            (count) => count + change.amount,
            ifAbsent: () =>
                change.player.kratzerStartingScratches + change.amount,
          );
        }
      } else {
        final scratched = match.scratchedPlayer;
        if (scratched != null) {
          scratches.update(
            scratched,
            (count) => count + 1,
            ifAbsent: () => scratched.kratzerStartingScratches + 1,
          );
        }
      }
      if (match.manualScratchAdjustment != 0) {
        for (final player in match.scratchEligiblePlayers) {
          scratches.update(
            player,
            (count) => count + match.manualScratchAdjustment,
            ifAbsent: () =>
                player.kratzerStartingScratches + match.manualScratchAdjustment,
          );
        }
      }
      for (final bonus in match.kratzerBonusLives) {
        scratches.update(
          bonus.player,
          (count) => count - 1,
          ifAbsent: () => bonus.player.kratzerStartingScratches - 1,
        );
      }
    }
    return scratches;
  }

  bool wasEliminatedInRound({
    required Iterable<GroupMatch> round,
    required List<TournamentPlayer> activePlayers,
  }) {
    final active = activePlayers.toSet();
    return round
        .expand((match) => match.scratchEligiblePlayers)
        .any((player) => !active.contains(player));
  }

  List<KratzerRoundAssignment> assignNextRound({
    required List<TournamentPlayer> activePlayers,
    required List<TournamentPlayer> eliminatedPlayers,
    required List<int> availableBoards,
    required int round,
    required List<GroupMatch> previousRound,
    required Iterable<GroupMatch> completedMatches,
    int? playersPerBoard,
    bool preferSameScratchCount = false,
    bool avoidRepeatedEncounters = true,
    bool playUntilElimination = false,
  }) {
    if (playUntilElimination && previousRound.isNotEmpty) {
      final active = activePlayers.toSet();
      final continuing = <KratzerRoundAssignment>[];
      final reservedBoards = <int>{};
      final continuingPlayers = <TournamentPlayer>{};
      for (final match in previousRound) {
        final eligible = match.scratchEligiblePlayers;
        if (eligible.length >= 2 &&
            eligible.every(active.contains) &&
            availableBoards.contains(match.boardNumber ?? 1) &&
            reservedBoards.add(match.boardNumber ?? 1)) {
          continuingPlayers.addAll(eligible);
          continuing.add(
            KratzerRoundAssignment(
              players: List.unmodifiable(match.players),
              scratchEligiblePlayers: List.unmodifiable(eligible),
              boardNumber: match.boardNumber ?? 1,
            ),
          );
        }
      }
      final freeBoards = availableBoards
          .where((board) => !reservedBoards.contains(board))
          .toList();
      final availablePlayers = activePlayers
          .where((player) => !continuingPlayers.contains(player))
          .toList();
      if (freeBoards.isEmpty || availablePlayers.length < 2) {
        return continuing;
      }
      return [
        ...continuing,
        ...assignRound(
          players: availablePlayers,
          eliminatedFillers: eliminatedPlayers,
          availableBoards: freeBoards,
          round: round,
          playersPerBoard: playersPerBoard,
          preferSameScratchCount:
              preferSameScratchCount || playUntilElimination,
          avoidRepeatedEncounters: avoidRepeatedEncounters,
          completedMatches: completedMatches,
        ),
      ];
    }

    return assignRound(
      players: activePlayers,
      eliminatedFillers: eliminatedPlayers,
      availableBoards: availableBoards,
      round: round,
      playersPerBoard: playersPerBoard,
      preferSameScratchCount: preferSameScratchCount,
      avoidRepeatedEncounters: avoidRepeatedEncounters,
      completedMatches: completedMatches,
    );
  }

  int requiredScratches(int playerCount, int lives) {
    if (playerCount < 1 || lives < 1) return 0;
    return (playerCount - 1) * lives;
  }

  int estimatedGameCount({
    required int playerCount,
    required int lives,
    required int boards,
    int? playersPerBoard,
    bool preferSameScratchCount = false,
    bool playUntilElimination = false,
  }) {
    if (playerCount <= 1 || lives < 1 || boards < 1) return 0;
    return estimateDuration(
      playerCount: playerCount,
      lives: lives,
      boards: boards,
      playersPerBoard: playersPerBoard,
      preferSameScratchCount: preferSameScratchCount,
      playUntilElimination: playUntilElimination,
      baseMatchMinutes: 0,
      boardIdleMinutes: 0,
    ).games;
  }

  KratzerDurationEstimate estimateDuration({
    required int playerCount,
    required int lives,
    required int boards,
    int? playersPerBoard,
    bool preferSameScratchCount = false,
    bool playUntilElimination = false,
    required double baseMatchMinutes,
    double boardIdleMinutes = 0,
  }) {
    if (playerCount <= 1 || lives < 1 || boards < 1) {
      return const KratzerDurationEstimate(games: 0, rounds: 0, minutes: 0);
    }
    final players = [
      for (var index = 1; index <= playerCount; index++)
        TournamentPlayer.generated(index),
    ];
    final scratches = <TournamentPlayer, int>{};
    var active = List<TournamentPlayer>.from(players);
    var round = 0;
    var games = 0;
    var minutes = 0.0;
    var previousRoundAssignments = <KratzerRoundAssignment>[];
    final completedMatches = <GroupMatch>[];
    final availableBoards = List.generate(boards, (index) => index + 1);
    while (active.length > 1 && round < playerCount * lives * 2) {
      final previousRoundMatches = completedMatches
          .where((match) => match.round == round)
          .toList();
      final assignments = previousRoundAssignments.isEmpty
          ? assignRound(
              players: active,
              eliminatedFillers: players
                  .where((p) => !active.contains(p))
                  .toList(),
              availableBoards: availableBoards,
              round: round + 1,
              playersPerBoard: playersPerBoard,
              preferSameScratchCount: preferSameScratchCount,
              completedMatches: completedMatches,
            )
          : assignNextRound(
              activePlayers: active,
              eliminatedPlayers: players
                  .where((player) => !active.contains(player))
                  .toList(),
              availableBoards: availableBoards,
              round: round + 1,
              previousRound: previousRoundMatches,
              completedMatches: completedMatches,
              playersPerBoard: playersPerBoard,
              preferSameScratchCount: preferSameScratchCount,
              playUntilElimination: playUntilElimination,
            );
      if (assignments.isEmpty) break;
      if (round > 0) minutes += boardIdleMinutes;
      round++;
      var longestMatchMinutes = 0.0;
      final currentRound = <GroupMatch>[];
      for (final assignment in assignments) {
        games++;
        final playerMultiplier = 1 + (assignment.players.length - 2) * 0.5;
        longestMatchMinutes =
            longestMatchMinutes > baseMatchMinutes * playerMultiplier
            ? longestMatchMinutes
            : baseMatchMinutes * playerMultiplier;
        final eligible = assignment.scratchEligiblePlayers;
        if (eligible.isNotEmpty) {
          final scratched = eligible.reduce(
            (current, candidate) =>
                (scratches[candidate] ?? 0) > (scratches[current] ?? 0)
                ? candidate
                : current,
          );
          scratches.update(scratched, (count) => count + 1, ifAbsent: () => 1);
          currentRound.add(
            GroupMatch(
              players: assignment.players,
              scratchEligiblePlayers: assignment.scratchEligiblePlayers,
              isKratzer: true,
              scratchedPlayer: scratched,
              round: round,
              boardNumber: assignment.boardNumber,
            ),
          );
        }
      }
      completedMatches.addAll(currentRound);
      previousRoundAssignments = assignments;
      minutes += longestMatchMinutes;
      active = [
        for (final player in players)
          if ((scratches[player] ?? 0) < lives) player,
      ];
    }
    return KratzerDurationEstimate(
      games: games,
      rounds: round,
      minutes: minutes.ceil(),
    );
  }

  List<TournamentPlayer> _rotate(List<TournamentPlayer> players, int offset) {
    return [...players.skip(offset), ...players.take(offset)];
  }
}
