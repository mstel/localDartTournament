part of '../../../../tournament_workspace.dart';

const String _doubleWinnersPrefix = 'Winners Runde ';
const String _doubleLosersPrefix = 'Losers Runde ';
const String _doubleGrandFinalLabel = 'Grand Final';
const String _doubleResetFinalLabel = 'Reset Final';

List<List<GroupMatch>> _buildDoubleEliminationRoundsFromSlots(
  List<TournamentPlayer> players,
  List<int?> slots,
) {
  if (players.length < 2 || slots.length < 2) {
    return const [];
  }

  final bracketSize = slots.length;
  TournamentEngine.ensurePhaseCapacity(
    tournamentEngine.doubleEliminationMatchSlotCount(bracketSize),
  );
  final firstWinnersRound = <GroupMatch>[];
  for (var index = 0; index < bracketSize; index += 2) {
    final homeSeed = slots[index];
    final awaySeed = slots[index + 1];
    final hasBye = homeSeed == null || awaySeed == null;
    firstWinnersRound.add(
      GroupMatch(
        homePlayer: homeSeed == null ? null : players[homeSeed - 1],
        awayPlayer: awaySeed == null ? null : players[awaySeed - 1],
        round: 1,
        allowsBye: true,
        label: hasBye ? _autoAdvanceLabel : '${_doubleWinnersPrefix}1',
      ),
    );
  }

  return _buildDoubleEliminationRoundsFromInitialRound(
    firstWinnersRound,
    bracketSize,
  );
}

List<List<GroupMatch>> _buildDoubleEliminationRoundsFromFirstRound(
  List<GroupMatch> firstRound,
) {
  if (firstRound.isEmpty) {
    return const [];
  }
  TournamentEngine.ensurePhaseCapacity(
    tournamentEngine.doubleEliminationMatchSlotCount(firstRound.length * 2),
  );

  final firstWinnersRound = [
    for (final match in firstRound)
      GroupMatch(
        homePlayer: match.homePlayer,
        awayPlayer: match.awayPlayer,
        round: 1,
        homeLegs: match.homeLegs,
        homeSets: match.homeSets,
        awaySets: match.awaySets,
        awayLegs: match.awayLegs,
        allowsBye: true,
        label: match.homePlayer == null || match.awayPlayer == null
            ? _autoAdvanceLabel
            : '${_doubleWinnersPrefix}1',
        isAnnulled: match.isAnnulled,
      ),
  ];

  return _buildDoubleEliminationRoundsFromInitialRound(
    firstWinnersRound,
    firstWinnersRound.length * 2,
  );
}

List<List<GroupMatch>> _buildDoubleEliminationRoundsFromInitialRound(
  List<GroupMatch> firstWinnersRound,
  int bracketSize,
) {
  final winnersRoundCount = _log2PowerOfTwo(bracketSize);
  final rounds = <List<GroupMatch>>[firstWinnersRound];
  var losersRoundNumber = 1;
  for (
    var winnersRoundNumber = 2;
    winnersRoundNumber <= winnersRoundCount;
    winnersRoundNumber++
  ) {
    final winnersMatchCount = bracketSize >> winnersRoundNumber;
    final column = <GroupMatch>[
      for (var index = 0; index < winnersMatchCount; index++)
        GroupMatch(
          round: rounds.length + 1,
          label: '$_doubleWinnersPrefix$winnersRoundNumber',
          allowsBye: true,
        ),
    ];

    if (winnersRoundNumber == 2) {
      final initialLosersMatchCount = bracketSize >> 2;
      column.addAll([
        for (var index = 0; index < initialLosersMatchCount; index++)
          GroupMatch(
            round: rounds.length + 1,
            label: '$_doubleLosersPrefix$losersRoundNumber',
            allowsBye: true,
          ),
      ]);
      losersRoundNumber++;
    }

    rounds.add(column);

    rounds.add([
      for (var index = 0; index < winnersMatchCount; index++)
        GroupMatch(
          round: rounds.length + 1,
          label: '$_doubleLosersPrefix$losersRoundNumber',
          allowsBye: true,
        ),
    ]);
    losersRoundNumber++;

    if (winnersRoundNumber < winnersRoundCount) {
      rounds.add([
        for (var index = 0; index < (winnersMatchCount ~/ 2); index++)
          GroupMatch(
            round: rounds.length + 1,
            label: '$_doubleLosersPrefix$losersRoundNumber',
            allowsBye: true,
          ),
      ]);
      losersRoundNumber++;
    }
  }

  rounds.add([
    GroupMatch(round: rounds.length + 1, label: _doubleGrandFinalLabel),
  ]);
  return rounds;
}

bool _doubleEliminationRoundsNeedRepair(List<List<GroupMatch>> rounds) {
  if (rounds.isEmpty || rounds.first.isEmpty) {
    return false;
  }

  final bracketSize = rounds.first.length * 2;
  final winnersRoundCount = _log2PowerOfTwo(bracketSize);
  if (_doubleWinnersRoundCount(rounds) != winnersRoundCount) {
    return true;
  }

  final expectedLosersCounts = _doubleExpectedLosersMatchCounts(bracketSize);
  if (_doubleLosersRoundCount(rounds) != expectedLosersCounts.length) {
    return true;
  }

  for (final round in rounds) {
    for (final match in round) {
      final label = match.label;
      if (label != null &&
          (label.startsWith(_doubleLosersPrefix) ||
              (label.startsWith(_doubleWinnersPrefix) &&
                  label != _doubleWinnersLabel(1))) &&
          !match.allowsBye) {
        return true;
      }
    }
  }

  for (var roundNumber = 2; roundNumber <= winnersRoundCount; roundNumber++) {
    final expectedCount = bracketSize >> roundNumber;
    if (_matchesWithLabel(rounds, _doubleWinnersLabel(roundNumber)).length !=
        expectedCount) {
      return true;
    }
  }

  for (var index = 0; index < expectedLosersCounts.length; index++) {
    if (_matchesWithLabel(rounds, _doubleLosersLabel(index + 1)).length !=
        expectedLosersCounts[index]) {
      return true;
    }
  }

  return false;
}

List<int> _doubleExpectedLosersMatchCounts(int bracketSize) {
  final winnersRoundCount = _log2PowerOfTwo(bracketSize);
  final counts = <int>[];
  for (
    var winnersRoundNumber = 2;
    winnersRoundNumber <= winnersRoundCount;
    winnersRoundNumber++
  ) {
    final winnersMatchCount = bracketSize >> winnersRoundNumber;
    if (winnersRoundNumber == 2) {
      counts.add(bracketSize >> 2);
    }
    counts.add(winnersMatchCount);
    if (winnersRoundNumber < winnersRoundCount) {
      counts.add(winnersMatchCount ~/ 2);
    }
  }
  return counts;
}

String _doubleWinnersLabel(int roundNumber) {
  return '$_doubleWinnersPrefix$roundNumber';
}

String _doubleLosersLabel(int roundNumber) {
  return '$_doubleLosersPrefix$roundNumber';
}

List<GroupMatch> _doubleWinnersRoundMatches(
  List<List<GroupMatch>> rounds,
  int roundNumber, {
  bool includeAutoAdvances = false,
}) {
  if (roundNumber == 1 && includeAutoAdvances && rounds.isNotEmpty) {
    return rounds.first;
  }

  return _matchesWithLabel(rounds, _doubleWinnersLabel(roundNumber));
}

int? _doubleRoundNumber(String? label, String prefix) {
  if (label == null || !label.startsWith(prefix)) {
    return null;
  }
  return int.tryParse(label.substring(prefix.length));
}

/// A match has a final outcome once no later result can change it.
bool _doubleMatchHasFinalOutcome(GroupMatch match) =>
    match.isAnnulled ||
    match.matchOutcome == MatchOutcome.voided ||
    match.hasResult;

/// Matches whose participants are final.
///
/// Every double-elimination match carries `allowsBye`, so `winner` alone
/// cannot distinguish a real bye from a match with one pending participant.
/// A match is settled when it has a final outcome, or when all of its bracket
/// sources are settled and it cannot receive another participant (a real bye
/// or an empty slot).
Map<GroupMatch, bool> _settledDoubleEliminationMatches(
  List<List<GroupMatch>> rounds,
) {
  final sources = _doubleSourceMatches(rounds);
  final settled = <GroupMatch, bool>{};
  bool isSettled(GroupMatch match) {
    final cached = settled[match];
    if (cached != null) return cached;
    // Guards against cycles in malformed legacy brackets.
    settled[match] = false;
    var value = _doubleMatchHasFinalOutcome(match);
    if (!value) {
      final source = sources[match];
      if (source == null) {
        // Only the opening round has fixed participants without sources. A
        // later match without source metadata is treated as undecided rather
        // than as a bye.
        value =
            rounds.isNotEmpty &&
            rounds.first.contains(match) &&
            !match.hasPlayers;
      } else {
        final first = source.first == null || isSettled(source.first!);
        final second = source.second == null || isSettled(source.second!);
        value = first && second && !match.hasPlayers;
      }
    }
    settled[match] = value;
    return value;
  }

  for (final round in rounds) {
    for (final match in round) {
      isSettled(match);
    }
  }
  return settled;
}

int _doubleWinnersRoundCount(List<List<GroupMatch>> rounds) {
  var highest = 0;
  for (final round in rounds) {
    for (final match in round) {
      final number = _doubleRoundNumber(match.label, _doubleWinnersPrefix);
      if (number != null && number > highest) {
        highest = number;
      }
    }
  }
  return highest;
}

int _doubleLosersRoundCount(List<List<GroupMatch>> rounds) {
  var highest = 0;
  for (final round in rounds) {
    for (final match in round) {
      final number = _doubleRoundNumber(match.label, _doubleLosersPrefix);
      if (number != null && number > highest) {
        highest = number;
      }
    }
  }
  return highest;
}
