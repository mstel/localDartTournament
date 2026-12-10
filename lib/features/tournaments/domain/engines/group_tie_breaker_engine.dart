import '../tournament_models.dart';

class GroupTieBreakerEngine {
  const GroupTieBreakerEngine();

  int compare(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers, {
    List<GroupMatch> matches = const [],
    TournamentGroup? group,
    List<PlayerStanding> standings = const [],
    int? beforeRound,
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
          buchholz(
            group,
            second.player,
            standings,
            beforeRound: beforeRound,
          ).compareTo(
            buchholz(group, first.player, standings, beforeRound: beforeRound),
          ),
        'medianBuchholz' when group != null =>
          medianBuchholz(
            group,
            second.player,
            standings,
            beforeRound: beforeRound,
          ).compareTo(
            medianBuchholz(
              group,
              first.player,
              standings,
              beforeRound: beforeRound,
            ),
          ),
        _ => 0,
      };
      if (comparison != 0) return comparison;
    }
    return _compareDecider(first, second, matches);
  }

  int buchholz(
    TournamentGroup group,
    TournamentPlayer player,
    List<PlayerStanding> standings, {
    int? beforeRound,
  }) {
    final pointsByPlayer = {
      for (final standing in standings) standing.player: standing.points,
    };
    return _opponentPoints(
      group,
      player,
      pointsByPlayer,
      beforeRound: beforeRound,
    ).fold(0, (total, points) => total + points);
  }

  int medianBuchholz(
    TournamentGroup group,
    TournamentPlayer player,
    List<PlayerStanding> standings, {
    int? beforeRound,
  }) {
    final pointsByPlayer = {
      for (final standing in standings) standing.player: standing.points,
    };
    final scores = _opponentPoints(
      group,
      player,
      pointsByPlayer,
      beforeRound: beforeRound,
    )..sort();
    if (scores.length < 3) {
      return scores.fold(0, (total, points) => total + points);
    }
    return scores
        .skip(1)
        .take(scores.length - 2)
        .fold(0, (total, points) => total + points);
  }

  List<int> _opponentPoints(
    TournamentGroup group,
    TournamentPlayer player,
    Map<TournamentPlayer, int> pointsByPlayer, {
    int? beforeRound,
  }) => [
    for (final match in group.matches)
      if (match.countsForStatistics &&
          (beforeRound == null || match.round < beforeRound) &&
          match.hasPlayers &&
          match.hasResult &&
          !match.isAnnulled &&
          !match.withdrawalIgnored &&
          (match.homePlayer == player || match.awayPlayer == player))
        pointsByPlayer[match.homePlayer == player
                ? match.awayPlayer
                : match.homePlayer] ??
            0,
  ];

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
      if (!isDirectMatch || !match.hasResult) continue;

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
