import '../tournament_models.dart';

/// Conservative proof: never treat a possible points tie as already won.
class QualificationCertainty {
  const QualificationCertainty();

  bool isCertain({
    required PlayerStanding standing,
    required int place,
    required int fixedPlaces,
    required List<PlayerStanding> standings,
    required List<GroupMatch> matches,
    required List<String> tieBreakers,
  }) {
    if (fixedPlaces < 1 || place > fixedPlaces) return false;
    if (matches.every((match) => match.isResolved)) return true;
    if (matches.any((match) => match.isDecider && !match.isResolved)) {
      return false;
    }
    // Swiss opponents in future rounds are not assigned yet. Their absence
    // must never be interpreted as zero remaining games for a player.
    if (matches.any((match) => !match.isResolved && !match.hasPlayers)) {
      return false;
    }
    // Points can only bound the final ranking when they are the first criterion.
    if (tieBreakers.isEmpty || tieBreakers.first != 'points') return false;
    final possibleOvertakers = standings.where((other) {
      if (other.player.name == standing.player.name) return false;
      final remaining = matches
          .where(
            (match) =>
                !match.isResolved &&
                !match.isDecider &&
                (match.homePlayer?.name == other.player.name ||
                    match.awayPlayer?.name == other.player.name),
          )
          .length;
      // Equal points may still mean a better final leg difference or another
      // tie-breaker. Independent upper bounds may delay certainty, never fake it.
      return other.points + remaining * 3 >= standing.points;
    }).length;
    return possibleOvertakers < fixedPlaces;
  }

  /// Proves a player cannot reach any of the fixed qualifying places.
  ///
  /// This deliberately uses only strict points leads over the player's
  /// maximum possible score. A tie is left undecided because later
  /// tie-breakers can still change its outcome.
  bool isEliminatedCertain({
    required PlayerStanding standing,
    required int place,
    required int fixedPlaces,
    required List<PlayerStanding> standings,
    required List<GroupMatch> matches,
    required List<String> tieBreakers,
    int? maxLegsPerMatch,
  }) {
    if (fixedPlaces < 1 || place <= fixedPlaces) return false;
    if (matches.every((match) => match.isResolved)) return true;
    if (matches.any((match) => match.isDecider && !match.isResolved)) {
      return false;
    }
    if (matches.any((match) => !match.isResolved && !match.hasPlayers)) {
      return false;
    }
    if (tieBreakers.isEmpty || tieBreakers.first != 'points') return false;

    final remainingMatches = matches
        .where(
          (match) =>
              !match.isResolved &&
              !match.isDecider &&
              (match.homePlayer?.name == standing.player.name ||
                  match.awayPlayer?.name == standing.player.name),
        )
        .length;
    final maximumPoints = standing.points + remainingMatches * 3;
    final guaranteedOvertakers = standings.where((other) {
      if (other.player.name == standing.player.name) return false;
      final otherRemainingMatches = matches
          .where(
            (match) =>
                !match.isResolved &&
                !match.isDecider &&
                (match.homePlayer?.name == other.player.name ||
                    match.awayPlayer?.name == other.player.name),
          )
          .length;
      if (other.points > maximumPoints) return true;
      if (other.points < maximumPoints) return false;

      for (final tieBreaker in tieBreakers.skip(1)) {
        switch (tieBreaker) {
          case 'legDifference':
            if (maxLegsPerMatch == null || maxLegsPerMatch < 1) return false;
            final playerMaximum =
                standing.legDifference + remainingMatches * maxLegsPerMatch;
            final opponentMinimum =
                other.legDifference - otherRemainingMatches * maxLegsPerMatch;
            if (opponentMinimum > playerMaximum) return true;
            if (opponentMinimum < playerMaximum) return false;
          case 'legsFor':
            if (maxLegsPerMatch == null || maxLegsPerMatch < 1) return false;
            final playerMaximum =
                standing.legsFor + remainingMatches * maxLegsPerMatch;
            if (other.legsFor > playerMaximum) return true;
            if (other.legsFor < playerMaximum) return false;
          case 'headToHead':
            if (matches.any(
              (match) =>
                  !match.isResolved &&
                  ((match.homePlayer?.name == standing.player.name &&
                          match.awayPlayer?.name == other.player.name) ||
                      (match.homePlayer?.name == other.player.name &&
                          match.awayPlayer?.name == standing.player.name)),
            )) {
              return false;
            }
            final comparison = _compareHeadToHead(other, standing, matches);
            if (comparison > 0) return true;
            if (comparison < 0) return false;
          default:
            return false;
        }
      }
      return false;
    }).length;
    return guaranteedOvertakers >= fixedPlaces;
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
      (match) =>
          match.countsForStatistics &&
          !match.isDecider &&
          ((match.homePlayer?.name == first.player.name &&
                  match.awayPlayer?.name == second.player.name) ||
              (match.homePlayer?.name == second.player.name &&
                  match.awayPlayer?.name == first.player.name)),
    )) {
      final firstIsHome = match.homePlayer?.name == first.player.name;
      final firstMatchLegs =
          (firstIsHome ? match.homeLegs : match.awayLegs) ?? 0;
      final secondMatchLegs =
          (firstIsHome ? match.awayLegs : match.homeLegs) ?? 0;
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

    final points = firstPoints.compareTo(secondPoints);
    if (points != 0) return points;
    final legDifference = (firstLegs - secondLegs).compareTo(
      secondLegs - firstLegs,
    );
    if (legDifference != 0) return legDifference;
    return firstLegs.compareTo(secondLegs);
  }
}
