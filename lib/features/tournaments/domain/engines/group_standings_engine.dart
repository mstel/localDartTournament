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
        if (group.tieManualOrder.isNotEmpty) {
          final aIndex = group.tieManualOrder.indexOf(
            a.player.tournamentIdentity,
          );
          final bIndex = group.tieManualOrder.indexOf(
            b.player.tournamentIdentity,
          );
          final aPosition = aIndex < 0 ? 0x7fffffff : aIndex;
          final bPosition = bIndex < 0 ? 0x7fffffff : bIndex;
          if (aPosition != bPosition) {
            return aPosition.compareTo(bPosition);
          }
        }
        if (tournament != null && group.tieResolutionSeed != 0) {
          final aId = a.player.tournamentIdentity;
          final bId = b.player.tournamentIdentity;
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
      for (final player in group.players)
        player.tournamentIdentity: PlayerStanding(player),
    };
    for (final standing in standings.values) {
      standing.eloRating = _eloFor(tournament, standing.player);
      standing.byes = group.matches
          .where(
            (match) =>
                !match.isAnnulled &&
                !match.withdrawalIgnored &&
                match.allowsBye &&
                match.winner == standing.player,
          )
          .length;
    }

    for (final match in group.matches.where(
      (match) => match.countsForStatistics && !match.isDecider,
    )) {
      final homePlayer = match.homePlayer;
      final awayPlayer = match.awayPlayer;
      if (homePlayer == null || awayPlayer == null) continue;
      final home = standings[homePlayer.tournamentIdentity];
      final away = standings[awayPlayer.tournamentIdentity];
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
      if (group.tieManualOrder.isNotEmpty) {
        final aIndex = group.tieManualOrder.indexOf(
          a.player.tournamentIdentity,
        );
        final bIndex = group.tieManualOrder.indexOf(
          b.player.tournamentIdentity,
        );
        final aPosition = aIndex < 0 ? 0x7fffffff : aIndex;
        final bPosition = bIndex < 0 ? 0x7fffffff : bIndex;
        if (aPosition != bPosition) {
          return aPosition.compareTo(bPosition);
        }
      }
      if (tournament != null && group.tieResolutionSeed != 0) {
        final aId = a.player.tournamentIdentity;
        final bId = b.player.tournamentIdentity;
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
    return const GroupTieBreakerEngine().compare(
      first,
      second,
      tieBreakers,
      matches: matches,
      group: group,
      standings: standings,
    );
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
}
