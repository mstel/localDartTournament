import '../tournament_models.dart';

class QualificationPlayoffBracketEngine {
  const QualificationPlayoffBracketEngine();

  List<List<GroupMatch>> buildRounds({
    required List<TournamentPlayer> seededPlayers,
    required int advancingCount,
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
        final isBye = targetIndex >= matchCount;
        final firstSourceIndex = isBye
            ? matchCount * 2 + targetIndex - matchCount
            : targetIndex * 2;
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
    if (participantCount <= advancingCount * 2) {
      return advancingCount;
    }
    if (participantCount <= advancingCount * 4) {
      return advancingCount * 2;
    }
    return (participantCount + 1) ~/ 2;
  }

  List<GroupMatch> _buildParticipantRound(
    List<TournamentPlayer> players, {
    required int survivorCount,
    required int roundNumber,
  }) {
    final gameCount = players.length - survivorCount;
    final byeCount = survivorCount * 2 - players.length;
    final byePlayers = players.take(byeCount).toList();
    final gamePlayers = players.skip(byeCount).toList();

    return [
      for (var index = 0; index < gameCount; index++)
        GroupMatch(
          homePlayer: gamePlayers[index],
          awayPlayer: gamePlayers[gamePlayers.length - index - 1],
          round: roundNumber,
        ),
      for (final player in byePlayers)
        GroupMatch(homePlayer: player, round: roundNumber, allowsBye: true),
    ];
  }

  List<GroupMatch> _buildEmptyRound({
    required int participantCount,
    required int survivorCount,
    required int roundNumber,
  }) {
    final gameCount = participantCount - survivorCount;
    return [
      for (var index = 0; index < survivorCount; index++)
        GroupMatch(round: roundNumber, allowsBye: index >= gameCount),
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
        ..isAnnulled = false;
    }
    target
      ..homePlayer = home
      ..awayPlayer = away;
  }
}
