import '../tournament_models.dart';
import '../../application/player_withdrawal_service.dart';
import 'group_tie_breaker_engine.dart';
import '../../modes/swiss/swiss_engine.dart';

class GroupStandingsEngine {
  const GroupStandingsEngine();

  List<PlayerStanding> calculate(
    TournamentGroup group,
    List<String> tieBreakers, {
    CreatedTournament? tournament,
  }) {
    if (group.playType == 'swiss') {
      final eloRatings =
          tournament != null &&
              tournament.countsForRanking &&
              tournament.rankingIds.isNotEmpty
          ? tournament.tieBreakEloRatings
          : const <String, int>{};
      final rows = SwissEngine.standings(
        group,
        tieBreakers: tieBreakers,
        eloRatings: eloRatings,
      );
      for (final row in rows) {
        row.eloRating = _eloFor(tournament, row.player);
        row.buchholz = SwissEngine.buchholz(group, row.player, rows);
        row.medianBuchholz = SwissEngine.medianBuchholz(
          group,
          row.player,
          rows,
        );
      }
      rows.sort((a, b) {
        final comparison = compare(
          a,
          b,
          tieBreakers,
          matches: group.matches,
          group: group,
          standings: rows,
        );
        if (comparison != 0) return comparison;
        if (tournament != null && group.tieResolutionSeed != 0) {
          final aId = a.player.profileId ?? a.player.name;
          final bId = b.player.profileId ?? b.player.name;
          final drawComparison =
              _stableTieDrawKey(
                '${tournament.id}|${group.tieResolutionSeed}|${group.name}|$aId',
              ).compareTo(
                _stableTieDrawKey(
                  '${tournament.id}|${group.tieResolutionSeed}|${group.name}|$bId',
                ),
              );
          if (drawComparison != 0) return drawComparison;
        }
        return a.player.name.compareTo(b.player.name);
      });
      if (tournament == null) return rows;
      return [
        ...rows.where(
          (row) =>
              PlayerWithdrawalService.policy(tournament, row.player) == null,
        ),
        ...rows.where(
          (row) =>
              PlayerWithdrawalService.policy(tournament, row.player) != null,
        ),
      ];
    }
    final standings = {
      for (final player in group.players) player.name: PlayerStanding(player),
    };
    for (final standing in standings.values) {
      standing.eloRating = _eloFor(tournament, standing.player);
    }

    for (final match in group.matches.where(
      (match) => match.countsForStatistics && !match.isDecider,
    )) {
      final homePlayer = match.homePlayer;
      final awayPlayer = match.awayPlayer;
      if (homePlayer == null || awayPlayer == null) continue;
      final home = standings[homePlayer.name];
      final away = standings[awayPlayer.name];
      if (home == null || away == null) continue;
      final homeLegs = match.homeLegs ?? 0;
      final awayLegs = match.awayLegs ?? 0;

      home.played++;
      home.legsFor += homeLegs;
      home.legsAgainst += awayLegs;
      away.played++;
      away.legsFor += awayLegs;
      away.legsAgainst += homeLegs;

      if (match.winner == homePlayer) {
        home.wins++;
        home.points += 3;
        away.losses++;
      } else if (match.winner == awayPlayer) {
        away.wins++;
        away.points += 3;
        home.losses++;
      } else {
        home.draws++;
        home.points++;
        away.draws++;
        away.points++;
      }
    }

    final sorted = standings.values.toList();
    for (final standing in sorted) {
      standing.buchholz = const GroupTieBreakerEngine().buchholz(
        group,
        standing.player,
        sorted,
      );
      standing.medianBuchholz = const GroupTieBreakerEngine().medianBuchholz(
        group,
        standing.player,
        sorted,
      );
    }
    sorted.sort((a, b) {
      if (tournament != null) {
        final withdrawalOrder =
            (PlayerWithdrawalService.policy(tournament, a.player) == null
                    ? 0
                    : 1)
                .compareTo(
                  PlayerWithdrawalService.policy(tournament, b.player) == null
                      ? 0
                      : 1,
                );
        if (withdrawalOrder != 0) return withdrawalOrder;
      }
      final comparison = compare(
        a,
        b,
        tieBreakers,
        matches: group.matches,
        group: group,
        standings: sorted,
      );
      if (comparison != 0) return comparison;
      if (tournament != null && group.tieResolutionSeed != 0) {
        final aId = a.player.profileId ?? a.player.name;
        final bId = b.player.profileId ?? b.player.name;
        final drawComparison =
            _stableTieDrawKey(
              '${tournament.id}|${group.tieResolutionSeed}|${group.name}|$aId',
            ).compareTo(
              _stableTieDrawKey(
                '${tournament.id}|${group.tieResolutionSeed}|${group.name}|$bId',
              ),
            );
        if (drawComparison != 0) return drawComparison;
      }
      return a.player.name.compareTo(b.player.name);
    });
    return sorted;
  }

  static int _stableTieDrawKey(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  int compare(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers, {
    List<GroupMatch> matches = const [],
    TournamentGroup? group,
    List<PlayerStanding> standings = const [],
  }) {
    for (final rule in tieBreakers) {
      final comparison = switch (rule) {
        'points' => second.points.compareTo(first.points),
        'legDifference' => second.legDifference.compareTo(first.legDifference),
        'legsFor' => second.legsFor.compareTo(first.legsFor),
        'elo' when first.eloRating != null && second.eloRating != null =>
          second.eloRating!.compareTo(first.eloRating!),
        'headToHead' => _compareHeadToHead(first, second, matches),
        'buchholz' when group != null =>
          const GroupTieBreakerEngine()
              .buchholz(group, second.player, standings)
              .compareTo(
                const GroupTieBreakerEngine().buchholz(
                  group,
                  first.player,
                  standings,
                ),
              ),
        'medianBuchholz' when group != null =>
          const GroupTieBreakerEngine()
              .medianBuchholz(group, second.player, standings)
              .compareTo(
                const GroupTieBreakerEngine().medianBuchholz(
                  group,
                  first.player,
                  standings,
                ),
              ),
        _ => 0,
      };
      if (comparison != 0) return comparison;
    }
    return _compareDecider(first, second, matches);
  }

  int? _eloFor(CreatedTournament? tournament, TournamentPlayer player) {
    if (tournament == null ||
        !tournament.countsForRanking ||
        tournament.rankingIds.isEmpty ||
        player.isTeam) {
      return null;
    }
    return tournament.tieBreakEloRatings[player.profileId] ??
        tournament.tieBreakEloRatings[player.name] ??
        tournament.tieBreakEloRatings[player.name.trim().toLowerCase()];
  }

  int _compareHeadToHead(
    PlayerStanding first,
    PlayerStanding second,
    List<GroupMatch> matches,
  ) {
    var firstPoints = 0;
    var secondPoints = 0;
    var firstLegs = 0;
    var secondLegs = 0;

    for (final match in matches.where(
      (match) => match.countsForStatistics && !match.isDecider,
    )) {
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home == null || away == null) continue;
      final isDirectMatch =
          (home.name == first.player.name && away.name == second.player.name) ||
          (home.name == second.player.name && away.name == first.player.name);
      if (!isDirectMatch) continue;

      final firstIsHome = home.name == first.player.name;
      final firstMatchLegs = firstIsHome ? match.homeLegs! : match.awayLegs!;
      final secondMatchLegs = firstIsHome ? match.awayLegs! : match.homeLegs!;
      firstLegs += firstMatchLegs;
      secondLegs += secondMatchLegs;

      if (match.winner?.name == first.player.name) {
        firstPoints += 3;
      } else if (match.winner?.name == second.player.name) {
        secondPoints += 3;
      } else {
        firstPoints++;
        secondPoints++;
      }
    }

    final points = secondPoints.compareTo(firstPoints);
    if (points != 0) return points;
    final difference = (secondLegs - firstLegs).compareTo(
      firstLegs - secondLegs,
    );
    if (difference != 0) return difference;
    return secondLegs.compareTo(firstLegs);
  }

  int _compareDecider(
    PlayerStanding first,
    PlayerStanding second,
    List<GroupMatch> matches,
  ) {
    var firstPoints = 0;
    var secondPoints = 0;
    var firstLegsFor = 0;
    var secondLegsFor = 0;
    var firstLegsAgainst = 0;
    var secondLegsAgainst = 0;
    for (final match in matches.where(
      (match) => match.isDecider && match.hasResult,
    )) {
      final home = match.homePlayer;
      final away = match.awayPlayer;
      if (home == null || away == null) continue;
      final firstIsHome = home.name == first.player.name;
      final firstIsAway = away.name == first.player.name;
      final secondIsHome = home.name == second.player.name;
      final secondIsAway = away.name == second.player.name;
      if (!(firstIsHome || firstIsAway) && !(secondIsHome || secondIsAway)) {
        continue;
      }
      final homeLegs = match.homeLegs ?? 0;
      final awayLegs = match.awayLegs ?? 0;
      if (firstIsHome || firstIsAway) {
        if (firstIsHome) {
          firstLegsFor += homeLegs;
          firstLegsAgainst += awayLegs;
        } else {
          firstLegsFor += awayLegs;
          firstLegsAgainst += homeLegs;
        }
      }
      if (secondIsHome || secondIsAway) {
        if (secondIsHome) {
          secondLegsFor += homeLegs;
          secondLegsAgainst += awayLegs;
        } else {
          secondLegsFor += awayLegs;
          secondLegsAgainst += homeLegs;
        }
      }
      if (firstIsHome || firstIsAway) {
        firstPoints += match.winner?.name == first.player.name
            ? 3
            : match.winner == null
            ? 1
            : 0;
      }
      if (secondIsHome || secondIsAway) {
        secondPoints += match.winner?.name == second.player.name
            ? 3
            : match.winner == null
            ? 1
            : 0;
      }
    }
    final points = secondPoints.compareTo(firstPoints);
    if (points != 0) return points;
    final legDifference = (secondLegsFor - secondLegsAgainst).compareTo(
      firstLegsFor - firstLegsAgainst,
    );
    if (legDifference != 0) return legDifference;
    return secondLegsFor.compareTo(firstLegsFor);
  }
}
