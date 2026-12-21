import 'dart:math';

import '../../tournaments/application/player_withdrawal_service.dart';
import '../../tournaments/domain/tournament_models.dart';

const int defaultEloRating = 1000;
const int defaultNewPlayerK = 25;
const int defaultNormalPlayerK = 15;
const int defaultMatchesBeforeNormal = 10;
const int defaultProRatingThreshold = 2400;

typedef _PendingRankedMatch = ({
  CreatedTournament tournament,
  GroupMatch match,
  int matchIndex,
});

typedef _EloReplayEvent = ({
  DateTime date,
  CreatedTournament tournament,
  _PendingRankedMatch? match,
});

typedef _EloReplayResult = ({
  Map<String, LocalEloPlayer> players,
  Map<String, List<LocalEloHistoryItem>> history,
  Map<String, LocalEloMatchDelta> matchDeltas,
});

bool _countsForElo(GroupMatch match) {
  if (match.isDecider) return false;
  return switch (match.matchOutcome) {
    MatchOutcome.regular || MatchOutcome.draw => true,
    MatchOutcome.forfeit =>
      match.startedAt != null ||
          match.startedPlayers != null ||
          match.bestPerformances.isNotEmpty,
    MatchOutcome.walkover ||
    MatchOutcome.disqualified ||
    MatchOutcome.sharedDecider ||
    MatchOutcome.abandoned ||
    MatchOutcome.voided => false,
  };
}

int eloDelta(
  int rating,
  int opponentRating,
  double score, {
  int kFactor = 15,
}) => (kFactor * (score - eloExpectedScore(rating, opponentRating))).round();

double eloExpectedScore(int rating, int opponentRating) =>
    1 / (1 + pow(10, (opponentRating - rating) / 400));

int eloKFactorForMatches(
  int matches, {
  int rating = defaultEloRating,
  int newPlayerK = defaultNewPlayerK,
  int normalPlayerK = defaultNormalPlayerK,
  int proPlayerK = defaultNormalPlayerK,
  int matchesBeforeNormal = defaultMatchesBeforeNormal,
  int proRatingThreshold = defaultProRatingThreshold,
}) => rating >= proRatingThreshold
    ? proPlayerK
    : matches < matchesBeforeNormal
    ? newPlayerK
    : normalPlayerK;

class LocalEloPlayer {
  LocalEloPlayer({
    required this.id,
    required this.name,
    this.rating = defaultEloRating,
  });
  final String id;
  final String name;
  int rating;
  int matches = 0, wins = 0, losses = 0, draws = 0;
}

enum LocalEloDecayReason { missedTournament, extendedInactivity }

class LocalEloHistoryItem {
  const LocalEloHistoryItem({
    required this.tournamentId,
    required this.matchIndex,
    required this.playedAt,
    required this.tournamentName,
    required this.opponentName,
    required this.score,
    required this.delta,
    required this.ratingAfter,
    required this.kFactor,
    required this.expectedScore,
    this.decayReason,
    this.missedTournamentCount,
  });
  final String tournamentId;
  final int matchIndex;
  final DateTime playedAt;
  final String tournamentName, opponentName, score;
  final int delta, ratingAfter, kFactor;
  final double expectedScore;
  final LocalEloDecayReason? decayReason;
  final int? missedTournamentCount;

  int get ratingBefore => ratingAfter - delta;
}

class LocalEloSnapshot {
  const LocalEloSnapshot(
    this.entries,
    this.history, {
    this.matchDeltas = const {},
    List<LocalEloPlayer>? allMembers,
    Set<String>? hypotheticalPlayerIds,
    this.hypotheticalMatchDeltas = const {},
    this.hypotheticalHistory = const {},
  }) : allMembers = allMembers ?? entries,
       hypotheticalPlayerIds = hypotheticalPlayerIds ?? const <String>{};

  /// Gewertete Spieler (nach Teilnahme-Schwelle).
  final List<LocalEloPlayer> entries;

  /// Alle Ranking-Mitglieder, auch die unter der Teilnahme-Schwelle.
  ///
  /// Für hypothetische Mitglieder stehen hier die projizierten Werte aus der
  /// What-if-Replay mit Teilnahme-Schwelle 0.
  final List<LocalEloPlayer> allMembers;

  /// Mitglieder ohne gewertete Partie; ihre offiziellen Werte sind hypothetisch.
  final Set<String> hypotheticalPlayerIds;

  /// Offizielle Historie und Match-Deltas (mit Teilnahme-Schwelle).
  final Map<String, List<LocalEloHistoryItem>> history;
  final Map<String, LocalEloMatchDelta> matchDeltas;

  /// What-if-Replay ohne Teilnahme-Schwelle für hypothetische Mitglieder.
  ///
  /// Die Werte werden auch für den gewerteten Gegner in einem solchen Match
  /// bereitgestellt, damit dessen Projektion nicht verloren geht.
  final Map<String, LocalEloMatchDelta> hypotheticalMatchDeltas;
  final Map<String, List<LocalEloHistoryItem>> hypotheticalHistory;

  bool isHypothetical(String playerId) =>
      hypotheticalPlayerIds.contains(playerId);
}

class LocalEloMatchDelta {
  const LocalEloMatchDelta({this.home, this.away});

  final int? home;
  final int? away;
}

class LocalEloCalculator {
  const LocalEloCalculator();

  LocalEloSnapshot calculate({
    required Map<String, String> players,
    required List<CreatedTournament> tournaments,
    String rankingId = '',
    int startRating = defaultEloRating,
    int newPlayerK = defaultNewPlayerK,
    int normalPlayerK = defaultNormalPlayerK,
    int proPlayerK = defaultNormalPlayerK,
    int matchesBeforeNormal = defaultMatchesBeforeNormal,
    int proRatingThreshold = defaultProRatingThreshold,
    int minimumParticipationTournaments = 0,
    bool allowDecayBelowStartRating = false,
    bool absenceDecayEnabled = false,
    int absenceDecayPoints = 0,
    bool inactivityDecayEnabled = false,
    int inactivityGraceTournaments = 0,
    int inactivityDecayPoints = 0,
    bool countUnassignedPlayers = false,
    int? validFromYear,
    int? validToYear,
    DateTime? validFromDate,
    DateTime? validToDate,
    DateTime? now,
  }) {
    final initialPlayers = <String, LocalEloPlayer>{
      for (final item in players.entries)
        item.key: LocalEloPlayer(
          id: item.key,
          name: item.value,
          rating: startRating,
        ),
    };
    final rankingPlayerIds = players.keys.toSet();
    final ordered = tournaments.toList()
      ..sort((a, b) {
        final time = _date(a).compareTo(_date(b));
        return time == 0 ? a.id.compareTo(b.id) : time;
      });
    final rankedMatches = <_PendingRankedMatch>[
      for (final tournament in ordered)
        if (tournament.countsForRanking &&
            tournament.rankingIds.contains(rankingId) &&
            (validFromYear == null ||
                _date(tournament).year >= validFromYear) &&
            (validToYear == null || _date(tournament).year <= validToYear))
          for (final indexedMatch in _matches(
            tournament,
          ).toList().asMap().entries)
            if (indexedMatch.value.hasResult &&
                _countsForElo(indexedMatch.value) &&
                !indexedMatch.value.hasTeamParticipant &&
                indexedMatch.value.homePlayer != null &&
                indexedMatch.value.awayPlayer != null &&
                (validFromDate == null ||
                    !_dateOnly(
                      _matchDate(tournament, indexedMatch.value),
                    ).isBefore(_dateOnly(validFromDate))) &&
                (validToDate == null ||
                    !_dateOnly(
                      _matchDate(tournament, indexedMatch.value),
                    ).isAfter(_dateOnly(validToDate))))
              (
                tournament: tournament,
                match: indexedMatch.value,
                matchIndex: indexedMatch.key,
              ),
    ];
    rankedMatches.sort((a, b) {
      final time = _matchDate(
        a.tournament,
        a.match,
      ).compareTo(_matchDate(b.tournament, b.match));
      if (time != 0) return time;
      final tid = a.tournament.id.compareTo(b.tournament.id);
      if (tid != 0) return tid;
      return a.match.round.compareTo(b.match.round);
    });
    if (countUnassignedPlayers) {
      for (final row in rankedMatches) {
        for (final player in [row.match.homePlayer!, row.match.awayPlayer!]) {
          if (player.isGenerated || player.profileId != null) {
            continue;
          }
          final id = participantKey(
            row.tournament,
            player,
            includeUnassignedPlayers: true,
          );
          initialPlayers.putIfAbsent(
            id,
            () => LocalEloPlayer(id: id, name: player.name, rating: 1000),
          );
        }
      }
    }
    final tournamentParticipants = <String, Set<String>>{};
    final tournamentsPlayed = <String, Set<String>>{};
    for (final row in rankedMatches) {
      final homePlayer = row.match.homePlayer!;
      final awayPlayer = row.match.awayPlayer!;
      final homeId = participantKey(
        row.tournament,
        homePlayer,
        includeUnassignedPlayers: countUnassignedPlayers,
      );
      final awayId = participantKey(
        row.tournament,
        awayPlayer,
        includeUnassignedPlayers: countUnassignedPlayers,
      );
      if (homeId == awayId) continue;
      final homeRule = PlayerWithdrawalService.policy(
        row.tournament,
        homePlayer,
      );
      final awayRule = PlayerWithdrawalService.policy(
        row.tournament,
        awayPlayer,
      );
      if (rankingPlayerIds.contains(homePlayer.profileId) &&
          (homeRule?.countForRanking ?? true) &&
          (awayRule?.countOpponentsForRanking ?? true)) {
        (tournamentParticipants[row.tournament.id] ??= <String>{}).add(homeId);
        (tournamentsPlayed[homeId] ??= <String>{}).add(row.tournament.id);
      }
      if (rankingPlayerIds.contains(awayPlayer.profileId) &&
          (awayRule?.countForRanking ?? true) &&
          (homeRule?.countOpponentsForRanking ?? true)) {
        (tournamentParticipants[row.tournament.id] ??= <String>{}).add(awayId);
        (tournamentsPlayed[awayId] ??= <String>{}).add(row.tournament.id);
      }
    }
    _EloReplayResult replay(int minimumParticipations) {
      final entries = <String, LocalEloPlayer>{
        for (final item in initialPlayers.entries)
          item.key:
              LocalEloPlayer(
                  id: item.value.id,
                  name: item.value.name,
                  rating: item.value.rating,
                )
                ..matches = item.value.matches
                ..wins = item.value.wins
                ..losses = item.value.losses
                ..draws = item.value.draws,
      };
      final history = <String, List<LocalEloHistoryItem>>{};
      final matchDeltas = <String, LocalEloMatchDelta>{};
      final eligiblePlayers = minimumParticipations == 0
          ? entries.keys.toSet()
          : tournamentsPlayed.entries
                .where((entry) => entry.value.length >= minimumParticipations)
                .map((entry) => entry.key)
                .toSet();
      final pending = rankedMatches.where((row) {
        final home = row.match.homePlayer!;
        final away = row.match.awayPlayer!;
        final homeId = participantKey(
          row.tournament,
          home,
          includeUnassignedPlayers: countUnassignedPlayers,
        );
        final awayId = participantKey(
          row.tournament,
          away,
          includeUnassignedPlayers: countUnassignedPlayers,
        );
        return _eligible(
              home,
              homeId,
              eligiblePlayers,
              rankingPlayerIds,
              countUnassignedPlayers,
            ) &&
            _eligible(
              away,
              awayId,
              eligiblePlayers,
              rankingPlayerIds,
              countUnassignedPlayers,
            );
      }).toList();
      final replayEvents = <_EloReplayEvent>[];
      for (final tournamentId in tournamentParticipants.keys) {
        final tournamentRows = rankedMatches
            .where((row) => row.tournament.id == tournamentId)
            .toList();
        final tournament = tournamentRows.first.tournament;
        final firstDate = tournamentRows
            .map((row) => _matchDate(tournament, row.match))
            .reduce((left, right) => left.isBefore(right) ? left : right);
        replayEvents.add((
          date: firstDate,
          tournament: tournament,
          match: null,
        ));
      }
      replayEvents.addAll([
        for (final row in pending)
          (
            date: _matchDate(row.tournament, row.match),
            tournament: row.tournament,
            match: row,
          ),
      ]);
      replayEvents.sort((left, right) {
        final dateComparison = left.date.compareTo(right.date);
        if (dateComparison != 0) return dateComparison;
        final tournamentComparison = left.tournament.id.compareTo(
          right.tournament.id,
        );
        if (tournamentComparison != 0) return tournamentComparison;
        if (left.match == null) return right.match == null ? 0 : -1;
        if (right.match == null) return 1;
        return left.match!.matchIndex.compareTo(right.match!.matchIndex);
      });
      final missedTournamentStreaks = <String, int>{};
      for (final event in replayEvents) {
        final tournament = event.tournament;
        if (now != null &&
            validFromYear == null &&
            validToYear == null &&
            event.date.year != now.year) {
          continue;
        }
        final participants = (tournamentParticipants[tournament.id] ?? const {})
            .intersection(eligiblePlayers);
        if (event.match == null) {
          for (final playerId in rankingPlayerIds) {
            final player = entries[playerId];
            if (player == null || !eligiblePlayers.contains(playerId)) continue;
            if (participants.contains(player.id)) {
              missedTournamentStreaks[player.id] = 0;
              continue;
            }
            final missedCount = (missedTournamentStreaks[player.id] ?? 0) + 1;
            missedTournamentStreaks[player.id] = missedCount;
            final requestedAbsenceLoss = absenceDecayEnabled
                ? max(0, absenceDecayPoints)
                : 0;
            final requestedInactivityLoss =
                inactivityDecayEnabled &&
                    missedCount > inactivityGraceTournaments
                ? max(0, inactivityDecayPoints)
                : 0;
            final recipients =
                participants
                    .where(
                      (id) =>
                          id != player.id &&
                          rankingPlayerIds.contains(id) &&
                          entries.containsKey(id),
                    )
                    .toList()
                  ..sort();
            final requestedLoss =
                requestedAbsenceLoss + requestedInactivityLoss;
            if (requestedLoss == 0 || recipients.isEmpty) continue;
            final floor = allowDecayBelowStartRating ? 0 : startRating;
            final actualLoss = min(
              requestedLoss,
              max(0, player.rating - floor),
            );
            if (actualLoss == 0) continue;
            final appliedLosses = <(LocalEloDecayReason, int)>[];
            final absenceLoss =
                actualLoss * requestedAbsenceLoss ~/ requestedLoss;
            if (absenceLoss > 0) {
              appliedLosses.add((
                LocalEloDecayReason.missedTournament,
                absenceLoss,
              ));
            }
            final inactivityLoss = actualLoss - absenceLoss;
            if (inactivityLoss > 0) {
              appliedLosses.add((
                LocalEloDecayReason.extendedInactivity,
                inactivityLoss,
              ));
            }
            for (final (reason, loss) in appliedLosses) {
              player.rating -= loss;
              (history[player.id] ??= []).add(
                LocalEloHistoryItem(
                  tournamentId: tournament.id,
                  matchIndex: -1,
                  playedAt: event.date,
                  tournamentName: tournament.name,
                  opponentName: reason == LocalEloDecayReason.missedTournament
                      ? 'Eigenes Versäumnis'
                      : 'Eigene Inaktivität',
                  score: '-$loss',
                  delta: -loss,
                  ratingAfter: player.rating,
                  kFactor: 0,
                  expectedScore: 0,
                  decayReason: reason,
                  missedTournamentCount: missedCount,
                ),
              );
            }
            final share = actualLoss ~/ recipients.length;
            var remainder = actualLoss % recipients.length;
            final remainingGains = <String, int>{};
            for (final id in recipients) {
              final gain = share + (remainder > 0 ? 1 : 0);
              if (remainder > 0) remainder--;
              remainingGains[id] = gain;
            }
            final allocations = <String, List<(LocalEloDecayReason, int)>>{
              for (final id in recipients) id: [],
            };
            for (final (reason, loss) in appliedLosses) {
              var unallocated = loss;
              for (final id in recipients) {
                final gain = remainingGains[id]!;
                final allocation = min(gain, unallocated);
                if (allocation == 0) continue;
                allocations[id]!.add((reason, allocation));
                remainingGains[id] = gain - allocation;
                unallocated -= allocation;
                if (unallocated == 0) break;
              }
            }
            for (final id in recipients) {
              final recipient = entries[id]!;
              final totalGain = allocations[id]!.fold<int>(
                0,
                (sum, allocation) => sum + allocation.$2,
              );
              var ratingAfter = recipient.rating;
              recipient.rating += totalGain;
              for (final (reason, gain) in allocations[id]!) {
                ratingAfter += gain;
                (history[id] ??= []).add(
                  LocalEloHistoryItem(
                    tournamentId: tournament.id,
                    matchIndex: -1,
                    playedAt: event.date,
                    tournamentName: tournament.name,
                    opponentName: player.name,
                    score: '+$gain',
                    delta: gain,
                    ratingAfter: ratingAfter,
                    kFactor: 0,
                    expectedScore: 0,
                    decayReason: reason,
                    missedTournamentCount: missedCount,
                  ),
                );
              }
            }
          }
          continue;
        }
        final row = event.match!;
        final match = row.match;
        final date = event.date;
        final homeId = participantKey(
          tournament,
          match.homePlayer!,
          includeUnassignedPlayers: countUnassignedPlayers,
        );
        final awayId = participantKey(
          tournament,
          match.awayPlayer!,
          includeUnassignedPlayers: countUnassignedPlayers,
        );
        if (homeId == awayId) continue;
        final home = entries[homeId], away = entries[awayId];
        if (home == null || away == null) continue;
        final homeWon = match.winner == match.homePlayer;
        final awayWon = match.winner == match.awayPlayer;
        final draw = !homeWon && !awayWon && match.homeScore == match.awayScore;
        if (!homeWon && !awayWon && !draw) continue;
        final homeScore = draw
            ? .5
            : homeWon
            ? 1.0
            : 0.0;
        final homeExpected = eloExpectedScore(home.rating, away.rating);
        final homeK = eloKFactorForMatches(
          home.matches,
          rating: home.rating,
          newPlayerK: newPlayerK,
          normalPlayerK: normalPlayerK,
          proPlayerK: proPlayerK,
          matchesBeforeNormal: matchesBeforeNormal,
          proRatingThreshold: proRatingThreshold,
        );
        final awayK = eloKFactorForMatches(
          away.matches,
          rating: away.rating,
          newPlayerK: newPlayerK,
          normalPlayerK: normalPlayerK,
          proPlayerK: proPlayerK,
          matchesBeforeNormal: matchesBeforeNormal,
          proRatingThreshold: proRatingThreshold,
        );
        final homeDelta = eloDelta(
          home.rating,
          away.rating,
          homeScore,
          kFactor: homeK,
        );
        final awayDelta = eloDelta(
          away.rating,
          home.rating,
          1 - homeScore,
          kFactor: awayK,
        );
        final homeRule = PlayerWithdrawalService.policy(
          tournament,
          match.homePlayer!,
        );
        final awayRule = PlayerWithdrawalService.policy(
          tournament,
          match.awayPlayer!,
        );
        final countHome =
            (homeRule?.countForRanking ?? true) &&
            (awayRule?.countOpponentsForRanking ?? true);
        final countAway =
            (awayRule?.countForRanking ?? true) &&
            (homeRule?.countOpponentsForRanking ?? true);
        matchDeltas[_matchKey(tournament, row.matchIndex)] = LocalEloMatchDelta(
          home: countHome ? homeDelta : null,
          away: countAway ? awayDelta : null,
        );
        if (countHome) {
          home.rating += homeDelta;
          home.matches++;
        }
        if (countAway) {
          away.rating += awayDelta;
          away.matches++;
        }
        if (draw) {
          if (countHome) home.draws++;
          if (countAway) away.draws++;
        } else if (homeWon) {
          if (countHome) home.wins++;
          if (countAway) away.losses++;
        } else {
          if (countAway) away.wins++;
          if (countHome) home.losses++;
        }
        if (countHome) {
          (history[homeId] ??= []).add(
            LocalEloHistoryItem(
              tournamentId: tournament.id,
              matchIndex: row.matchIndex,
              playedAt: date,
              tournamentName: tournament.name,
              opponentName: away.name,
              score: match.scoreLabel,
              delta: homeDelta,
              ratingAfter: home.rating,
              kFactor: homeK,
              expectedScore: homeExpected,
            ),
          );
        }
        if (countAway) {
          (history[awayId] ??= []).add(
            LocalEloHistoryItem(
              tournamentId: tournament.id,
              matchIndex: row.matchIndex,
              playedAt: date,
              tournamentName: tournament.name,
              opponentName: home.name,
              score:
                  '${match.awayScore}:${match.homeScore}${match.hasSetScore ? ' Sets' : ''}',
              delta: awayDelta,
              ratingAfter: away.rating,
              kFactor: awayK,
              expectedScore: 1 - homeExpected,
            ),
          );
        }
      }
      return (players: entries, history: history, matchDeltas: matchDeltas);
    }

    final official = replay(minimumParticipationTournaments);
    final history = official.history;
    final matchDeltas = official.matchDeltas;
    final members =
        official.players.values
            .where((e) => rankingPlayerIds.contains(e.id))
            .toList()
          ..sort((a, b) => b.rating.compareTo(a.rating));
    final result =
        members.where((e) => e.matches > 0 || e.rating != startRating).toList()
          ..sort((a, b) => b.rating.compareTo(a.rating));
    final ratedIds = result.map((entry) => entry.id).toSet();
    final hypothetical = members
        .where((entry) => !ratedIds.contains(entry.id))
        .map((entry) => entry.id)
        .toSet();

    Map<String, LocalEloPlayer>? projectedPlayers;
    Map<String, List<LocalEloHistoryItem>>? projectedHistory;
    Map<String, LocalEloMatchDelta>? projectedMatchDeltas;
    if (minimumParticipationTournaments > 0 && hypothetical.isNotEmpty) {
      final projected = replay(0);
      projectedPlayers = projected.players;
      projectedHistory = projected.history;
      projectedMatchDeltas = projected.matchDeltas;
    }

    final allMembers = [
      for (final member in members)
        if (hypothetical.contains(member.id))
          if (projectedPlayers?[member.id] case final projected?)
            LocalEloPlayer(
                id: projected.id,
                name: projected.name,
                rating: projected.rating,
              )
              ..matches = projected.matches
              ..wins = projected.wins
              ..losses = projected.losses
              ..draws = projected.draws
          else
            member
        else
          member,
    ]..sort((a, b) => b.rating.compareTo(a.rating));

    return LocalEloSnapshot(
      result,
      history,
      matchDeltas: matchDeltas,
      allMembers: allMembers,
      hypotheticalPlayerIds: hypothetical,
      hypotheticalMatchDeltas: projectedMatchDeltas ?? const {},
      hypotheticalHistory: projectedHistory ?? const {},
    );
  }

  String? matchKey(CreatedTournament tournament, GroupMatch match) {
    final index = _matches(
      tournament,
    ).toList().indexWhere((candidate) => identical(candidate, match));
    return index < 0 ? null : _matchKey(tournament, index);
  }

  String participantKey(
    CreatedTournament tournament,
    TournamentPlayer player, {
    required bool includeUnassignedPlayers,
  }) {
    final id = player.profileId ?? player.name;
    if (player.profileId != null) return id;
    if (!includeUnassignedPlayers || player.isGenerated) return id;
    return 'local:${Uri.encodeComponent(tournament.id)}:'
        '${Uri.encodeComponent(id)}';
  }

  bool _eligible(
    TournamentPlayer player,
    String id,
    Set<String> eligiblePlayers,
    Set<String> rankingPlayerIds,
    bool countUnassignedPlayers,
  ) {
    if (player.profileId != null &&
        rankingPlayerIds.contains(player.profileId)) {
      return eligiblePlayers.contains(id);
    }
    return player.profileId == null &&
        countUnassignedPlayers &&
        !player.isGenerated;
  }

  String _matchKey(CreatedTournament tournament, int matchIndex) =>
      '${tournament.id}:$matchIndex';

  DateTime _date(CreatedTournament t) =>
      t.tournamentDate ?? t.startedAt ?? t.createdAt;
  DateTime _matchDate(CreatedTournament t, GroupMatch m) =>
      t.tournamentDate ?? m.finishedAt ?? m.startedAt ?? _date(t);
  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);
  Iterable<GroupMatch> _matches(CreatedTournament t) sync* {
    for (final stage in t.runStages) {
      if (stage is KnockoutTournamentRunStage) {
        yield* stage.matches;
      }
      if (stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          yield* group.matches;
          yield* group.knockoutRounds.expand((round) => round);
          yield* group.placementMatches;
        }
      }
    }
  }
}
