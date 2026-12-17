import '../tournament_models.dart';

/// Read-only fairness diagnostics for a Kratzer run.
///
/// The report is derived from completed matches and never participates in
/// pairing, elimination, life, or result calculations.
class KratzerFairnessAudit {
  const KratzerFairnessAudit();

  KratzerFairnessReport evaluate({
    required Iterable<TournamentPlayer> participants,
    required Iterable<GroupMatch> matches,
  }) {
    final participantList = participants.toList();
    final participantSet = participantList.toSet();
    final validMatches = matches.where((match) {
      return match.isKratzer &&
          match.manualScratchAdjustment == 0 &&
          match.hasResult &&
          match.scratchEligiblePlayers.length >= 2;
    }).toList();
    final gamesByPlayer = {for (final player in participantList) player: 0};
    final roundsByPlayer = {
      for (final player in participantList) player: <int>{},
    };
    final timesByPlayer = {
      for (final player in participantList) player: <_KratzerGameTime>[],
    };
    final repeatsByPlayer = {for (final player in participantList) player: 0};
    final pairMeetings = <String, int>{};
    var repeatedEncounters = 0;

    for (final match in validMatches) {
      final players = match.scratchEligiblePlayers
          .where(participantSet.contains)
          .toSet()
          .toList();
      for (final player in players) {
        gamesByPlayer.update(player, (count) => count + 1);
        roundsByPlayer[player]!.add(match.round);
        if (match.startedAt != null || match.finishedAt != null) {
          timesByPlayer[player]!.add(
            _KratzerGameTime(
              startedAt: match.startedAt,
              finishedAt: match.finishedAt,
            ),
          );
        }
      }
      for (var left = 0; left < players.length; left++) {
        for (var right = left + 1; right < players.length; right++) {
          final ids = [
            players[left].tournamentIdentity,
            players[right].tournamentIdentity,
          ]..sort();
          final pairKey = '${ids[0]}|${ids[1]}';
          final meetings = pairMeetings[pairKey] ?? 0;
          if (meetings > 0) {
            repeatedEncounters++;
            repeatsByPlayer.update(players[left], (count) => count + 1);
            repeatsByPlayer.update(players[right], (count) => count + 1);
          }
          pairMeetings[pairKey] = meetings + 1;
        }
      }
    }

    final totalGames = gamesByPlayer.values.fold<int>(0, (a, b) => a + b);
    final averageGames = participantList.isEmpty
        ? 0.0
        : totalGames / participantList.length;
    final latestRound = validMatches.fold<int>(
      0,
      (latest, match) => match.round > latest ? match.round : latest,
    );
    final playerReports =
        [
          for (final player in participantList)
            _playerReport(
              player,
              gamesPlayed: gamesByPlayer[player] ?? 0,
              roundsPlayed: roundsByPlayer[player] ?? const <int>{},
              latestRound: latestRound,
              repeatEncounters: repeatsByPlayer[player] ?? 0,
              gameTimes: timesByPlayer[player] ?? const <_KratzerGameTime>[],
              averageGames: averageGames,
            ),
        ]..sort((a, b) {
          final byName = a.player.name.toLowerCase().compareTo(
            b.player.name.toLowerCase(),
          );
          return byName != 0
              ? byName
              : a.player.tournamentIdentity.compareTo(
                  b.player.tournamentIdentity,
                );
        });

    return KratzerFairnessReport(
      players: List.unmodifiable(playerReports),
      completedMatches: validMatches.length,
      repeatedEncounters: repeatedEncounters,
      averageGamesPerPlayer: averageGames,
    );
  }

  KratzerPlayerFairnessReport _playerReport(
    TournamentPlayer player, {
    required int gamesPlayed,
    required Set<int> roundsPlayed,
    required int latestRound,
    required int repeatEncounters,
    required List<_KratzerGameTime> gameTimes,
    required double averageGames,
  }) {
    final orderedRounds = roundsPlayed.toList()..sort();
    final firstRound = orderedRounds.firstOrNull;
    final activeRoundSpan = firstRound == null
        ? 0
        : latestRound - firstRound + 1;
    final distinctParticipatedRounds = roundsPlayed.length;
    final orderedTimes =
        gameTimes
            .where((time) => time.startedAt != null && time.finishedAt != null)
            .toList()
          ..sort((a, b) => a.startedAt!.compareTo(b.startedAt!));
    final waits = <Duration>[];
    for (var index = 1; index < orderedTimes.length; index++) {
      final wait = orderedTimes[index].startedAt!.difference(
        orderedTimes[index - 1].finishedAt!,
      );
      if (!wait.isNegative) waits.add(wait);
    }

    return KratzerPlayerFairnessReport(
      player: player,
      gamesPlayed: gamesPlayed,
      roundsSatOut: activeRoundSpan - distinctParticipatedRounds,
      repeatEncounters: repeatEncounters,
      averageWait: waits.isEmpty
          ? null
          : Duration(
              microseconds:
                  waits.fold<int>(
                    0,
                    (sum, wait) => sum + wait.inMicroseconds,
                  ) ~/
                  waits.length,
            ),
      gamesFromAverage: gamesPlayed - averageGames,
    );
  }
}

class KratzerFairnessReport {
  const KratzerFairnessReport({
    required this.players,
    required this.completedMatches,
    required this.repeatedEncounters,
    required this.averageGamesPerPlayer,
  });

  final List<KratzerPlayerFairnessReport> players;
  final int completedMatches;
  final int repeatedEncounters;
  final double averageGamesPerPlayer;

  Map<String, Object?> toJson() => {
    'completedMatches': completedMatches,
    'repeatedEncounters': repeatedEncounters,
    'averageGamesPerPlayer': averageGamesPerPlayer,
    'players': players.map((player) => player.toJson()).toList(),
  };
}

class KratzerPlayerFairnessReport {
  const KratzerPlayerFairnessReport({
    required this.player,
    required this.gamesPlayed,
    required this.roundsSatOut,
    required this.repeatEncounters,
    required this.averageWait,
    required this.gamesFromAverage,
  });

  final TournamentPlayer player;
  final int gamesPlayed;
  final int roundsSatOut;
  final int repeatEncounters;
  final Duration? averageWait;
  final double gamesFromAverage;

  Map<String, Object?> toJson() => {
    'participantId': player.participantId,
    'playerName': player.name,
    'gamesPlayed': gamesPlayed,
    'roundsSatOut': roundsSatOut,
    'repeatEncounters': repeatEncounters,
    'averageWaitSeconds': averageWait?.inSeconds,
    'gamesFromAverage': gamesFromAverage,
  };
}

class _KratzerGameTime {
  const _KratzerGameTime({this.startedAt, this.finishedAt});

  final DateTime? startedAt;
  final DateTime? finishedAt;
}
