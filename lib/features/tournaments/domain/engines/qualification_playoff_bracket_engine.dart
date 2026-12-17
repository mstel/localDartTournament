import '../tournament_models.dart';

class QualificationPlayoffBracketEngine {
  const QualificationPlayoffBracketEngine();

  List<List<GroupMatch>> buildRounds({
    required List<TournamentPlayer> seededPlayers,
    required int advancingCount,
    Set<String> priorMatchups = const {},
  }) {
    final sizes = roundSizes(
      participantCount: seededPlayers.length,
      advancingCount: advancingCount,
    );
    final rounds = <List<GroupMatch>>[];
    var participantCount = seededPlayers.length;
    for (var index = 0; index < sizes.length; index++) {
      final survivorCount = sizes[index];
      rounds.add(
        index == 0
            ? _buildParticipantRound(
                seededPlayers,
                survivorCount: survivorCount,
                roundNumber: index + 1,
                priorMatchups: priorMatchups,
              )
            : _buildEmptyRound(
                participantCount: participantCount,
                survivorCount: survivorCount,
                roundNumber: index + 1,
              ),
      );
      participantCount = survivorCount;
    }

    return rounds;
  }

  List<int> roundSizes({
    required int participantCount,
    required int advancingCount,
  }) {
    if (participantCount < 2 ||
        advancingCount < 1 ||
        advancingCount >= participantCount) {
      throw ArgumentError(
        'Qualification playoffs need 2+ participants and 1 to n-1 winners.',
      );
    }

    final sizes = <int>[];
    var remainingParticipants = participantCount;
    while (remainingParticipants > advancingCount) {
      remainingParticipants = _nextRoundSize(
        remainingParticipants,
        advancingCount,
      );
      sizes.add(remainingParticipants);
    }
    return sizes;
  }

  int totalByeSlots({
    required int participantCount,
    required int advancingCount,
  }) {
    var previousRoundParticipants = participantCount;
    var total = 0;
    for (final roundSize in roundSizes(
      participantCount: participantCount,
      advancingCount: advancingCount,
    )) {
      total += 2 * roundSize - previousRoundParticipants;
      previousRoundParticipants = roundSize;
    }
    return total;
  }

  void advanceWinners(List<List<GroupMatch>> rounds) {
    for (var roundIndex = 0; roundIndex < rounds.length - 1; roundIndex++) {
      final currentRound = rounds[roundIndex];
      final nextRound = rounds[roundIndex + 1];
      final matchCount = currentRound.length - nextRound.length;
      final byeCount = nextRound.length * 2 - currentRound.length;
      if (matchCount < 0 ||
          byeCount < 0 ||
          matchCount + byeCount != nextRound.length) {
        throw StateError('Invalid qualification-playoff round structure.');
      }

      for (var targetIndex = 0; targetIndex < nextRound.length; targetIndex++) {
        final target = nextRound[targetIndex];
        final isBye = targetIndex < byeCount;
        final firstSourceIndex = isBye
            ? targetIndex
            : byeCount + (targetIndex - byeCount) * 2;
        final homeWinner = currentRound[firstSourceIndex].winner;
        final awayWinner = isBye
            ? null
            : currentRound[firstSourceIndex + 1].winner;

        _setParticipant(target, home: homeWinner, away: awayWinner);
        target
          ..allowsBye = isBye
          ..isAnnulled = false;
      }
    }
  }

  int _nextRoundSize(int participantCount, int advancingCount) {
    final half = (participantCount + 1) ~/ 2;
    return half < advancingCount ? advancingCount : half;
  }

  List<GroupMatch> _buildParticipantRound(
    List<TournamentPlayer> players, {
    required int survivorCount,
    required int roundNumber,
    required Set<String> priorMatchups,
  }) {
    final gameCount = players.length - survivorCount;
    final byeCount = survivorCount * 2 - players.length;
    final byePlayers = players.take(byeCount).toList();
    final gamePlayers = players.skip(byeCount).toList();
    final awayPlayers = gamePlayers.reversed.toList();
    final originalAwayPosition = Map<TournamentPlayer, int>.identity();
    for (var index = 0; index < awayPlayers.length; index++) {
      originalAwayPosition[awayPlayers[index]] = index;
    }
    var currentRepeats = _repeatCount(gamePlayers, awayPlayers, priorMatchups);
    while (currentRepeats > 0) {
      var bestFirst = -1;
      var bestSecond = -1;
      var bestRepeats = currentRepeats;
      var bestDisplacement = 0;
      for (var first = 0; first < awayPlayers.length; first++) {
        for (var second = first + 1; second < awayPlayers.length; second++) {
          final displacedPlayer = awayPlayers[first];
          awayPlayers[first] = awayPlayers[second];
          awayPlayers[second] = displacedPlayer;
          final repeats = _repeatCount(gamePlayers, awayPlayers, priorMatchups);
          awayPlayers[second] = awayPlayers[first];
          awayPlayers[first] = displacedPlayer;
          if (repeats >= currentRepeats) continue;
          final displacement =
              (originalAwayPosition[awayPlayers[first]]! - first).abs() +
              (originalAwayPosition[awayPlayers[second]]! - second).abs();
          if (bestFirst < 0 ||
              repeats < bestRepeats ||
              (repeats == bestRepeats && displacement < bestDisplacement)) {
            bestFirst = first;
            bestSecond = second;
            bestRepeats = repeats;
            bestDisplacement = displacement;
          }
        }
      }
      if (bestFirst < 0) break;
      final displacedPlayer = awayPlayers[bestFirst];
      awayPlayers[bestFirst] = awayPlayers[bestSecond];
      awayPlayers[bestSecond] = displacedPlayer;
      currentRepeats = bestRepeats;
    }

    return [
      for (final player in byePlayers)
        GroupMatch(homePlayer: player, round: roundNumber, allowsBye: true),
      for (var index = 0; index < gameCount; index++)
        GroupMatch(
          homePlayer: gamePlayers[index],
          awayPlayer: awayPlayers[index],
          round: roundNumber,
        ),
    ];
  }

  static String matchupKey(TournamentPlayer first, TournamentPlayer second) {
    final firstId = first.tournamentIdentity;
    final secondId = second.tournamentIdentity;
    return firstId.compareTo(secondId) < 0
        ? '$firstId|$secondId'
        : '$secondId|$firstId';
  }

  int _repeatCount(
    List<TournamentPlayer> homePlayers,
    List<TournamentPlayer> awayPlayers,
    Set<String> priorMatchups,
  ) {
    var repeats = 0;
    for (var index = 0; index < homePlayers.length; index++) {
      if (priorMatchups.contains(
        matchupKey(homePlayers[index], awayPlayers[index]),
      )) {
        repeats++;
      }
    }
    return repeats;
  }

  List<GroupMatch> _buildEmptyRound({
    required int participantCount,
    required int survivorCount,
    required int roundNumber,
  }) {
    final gameCount = participantCount - survivorCount;
    final byeCount = survivorCount - gameCount;
    return [
      for (var index = 0; index < byeCount; index++)
        GroupMatch(round: roundNumber, allowsBye: true),
      for (var index = 0; index < gameCount; index++)
        GroupMatch(round: roundNumber),
    ];
  }

  void _setParticipant(
    GroupMatch target, {
    required TournamentPlayer? home,
    required TournamentPlayer? away,
  }) {
    if (target.homePlayer != home || target.awayPlayer != away) {
      target
        ..homeLegs = null
        ..homeSets = null
        ..awaySets = null
        ..awayLegs = null
        ..clearOutcome()
        ..isAnnulled = false;
    }
    target
      ..homePlayer = home
      ..awayPlayer = away;
  }
}
