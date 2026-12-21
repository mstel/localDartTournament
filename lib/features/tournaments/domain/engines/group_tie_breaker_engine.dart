import '../tournament_models.dart';

class GroupTieBreakerEngine {
  const GroupTieBreakerEngine();

  String explainComparison(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers, {
    List<GroupMatch> matches = const [],
    TournamentGroup? group,
    List<PlayerStanding> standings = const [],
  }) {
    for (var index = 0; index < tieBreakers.length; index++) {
      final rule = tieBreakers[index];
      final comparison = compare(
        first,
        second,
        tieBreakers.take(index + 1).toList(),
        matches: matches,
        group: group,
        standings: standings,
      );
      if (comparison == 0) continue;
      final values = switch (rule) {
        'points' => '${first.points} : ${second.points}',
        'legDifference' => '${first.legDifference} : ${second.legDifference}',
        'legsFor' => '${first.legsFor} : ${second.legsFor}',
        'elo' => '${first.eloRating ?? '—'} : ${second.eloRating ?? '—'}',
        'buchholz' =>
          '${buchholz(group!, first.player, standings)} : '
              '${buchholz(group, second.player, standings)}',
        'medianBuchholz' =>
          '${medianBuchholz(group!, first.player, standings)} : '
              '${medianBuchholz(group, second.player, standings)}',
        'headToHead' => _headToHeadExplanation(
          first,
          second,
          tieBreakers.take(index).toList(),
          matches,
          group,
          standings,
        ),
        _ => '',
      };
      final criterion = switch (rule) {
        'points' => 'Matchpunkte',
        'legDifference' => 'Leg-Differenz',
        'legsFor' => 'Gewonnene Legs',
        'elo' => 'Elo-Snapshot',
        'buchholz' => 'Buchholz',
        'medianBuchholz' => 'Median-Buchholz',
        'headToHead' => 'Direkter Vergleich',
        _ => rule,
      };
      return '$criterion entscheidet (${first.player.name} : '
          '${second.player.name}): $values.';
    }
    if (_compareDecider(first, second, matches) != 0) {
      return 'Ein gespieltes Stechen entscheidet den Vergleich.';
    }
    return 'Gleichstand: Die aktiven Tie-Breaker unterscheiden die '
        'Teilnehmer nicht.';
  }

  String explainDetailedComparison(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers, {
    List<GroupMatch> matches = const [],
    TournamentGroup? group,
    List<PlayerStanding> standings = const [],
  }) {
    final details = <String>[];
    for (var index = 0; index < tieBreakers.length; index++) {
      final rule = tieBreakers[index];
      final value = switch (rule) {
        'points' => '${first.points} : ${second.points}',
        'legDifference' => '${first.legDifference} : ${second.legDifference}',
        'legsFor' => '${first.legsFor} : ${second.legsFor}',
        'elo' => '${first.eloRating ?? '—'} : ${second.eloRating ?? '—'}',
        'buchholz' when group != null =>
          '${buchholz(group, first.player, standings)} : '
              '${buchholz(group, second.player, standings)}',
        'medianBuchholz' when group != null =>
          '${medianBuchholz(group, first.player, standings)} : '
              '${medianBuchholz(group, second.player, standings)}',
        'headToHead' => _headToHeadExplanation(
          first,
          second,
          tieBreakers.take(index).toList(),
          matches,
          group,
          standings,
        ),
        _ => 'nicht verfügbar',
      };
      details.add('- ${_criterionName(rule)}: $value');
    }
    return [
      'Aktive Wertung (${first.player.name} : ${second.player.name}):',
      if (details.isEmpty) '- Keine aktiven Tie-Breaker.',
      ...details,
      'Entscheidung: ${explainComparison(first, second, tieBreakers, matches: matches, group: group, standings: standings)}',
    ].join('\n');
  }

  /// Compares each criterion using the denominator appropriate to that metric.
  ///
  /// Head-to-head is not comparable across groups. Elo remains an absolute
  /// snapshot; median Buchholz is averaged over the opponent scores retained.
  int compareAcrossGroups(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers,
  ) {
    for (final rule in tieBreakers) {
      final comparison = _compareAcrossGroupsByRule(first, second, rule);
      if (comparison != 0) return comparison;
    }
    return 0;
  }

  int _compareAcrossGroupsByRule(
    PlayerStanding first,
    PlayerStanding second,
    String rule,
  ) => switch (rule) {
    'points' => _compareRate(
      first.points,
      first.played + first.byes,
      second.points,
      second.played + second.byes,
    ),
    'legDifference' => _compareRate(
      first.legDifference,
      first.played,
      second.legDifference,
      second.played,
    ),
    'legsFor' => _compareRate(
      first.legsFor,
      first.played,
      second.legsFor,
      second.played,
    ),
    'buchholz' => _compareRate(
      first.buchholz,
      first.played + first.byes,
      second.buchholz,
      second.played + second.byes,
    ),
    'medianBuchholz' => _compareRate(
      first.medianBuchholz,
      _medianBuchholzSampleCount(first),
      second.medianBuchholz,
      _medianBuchholzSampleCount(second),
    ),
    'elo' when first.eloRating != null && second.eloRating != null =>
      second.eloRating!.compareTo(first.eloRating!),
    _ => 0,
  };

  int _medianBuchholzSampleCount(PlayerStanding standing) {
    final opponentCount = standing.played + standing.byes;
    return opponentCount >= 3 ? opponentCount - 2 : opponentCount;
  }

  String explainAcrossGroups(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers,
  ) {
    for (var index = 0; index < tieBreakers.length; index++) {
      final rule = tieBreakers[index];
      if (rule == 'headToHead') continue;
      final comparison = _compareAcrossGroupsByRule(first, second, rule);
      if (comparison == 0) continue;
      final value = switch (rule) {
        'points' => _rateLabel(
          first.points,
          first.played + first.byes,
          second.points,
          second.played + second.byes,
        ),
        'legDifference' => _rateLabel(
          first.legDifference,
          first.played,
          second.legDifference,
          second.played,
        ),
        'legsFor' => _rateLabel(
          first.legsFor,
          first.played,
          second.legsFor,
          second.played,
        ),
        'buchholz' => _rateLabel(
          first.buchholz,
          first.played + first.byes,
          second.buchholz,
          second.played + second.byes,
        ),
        'medianBuchholz' => _rateLabel(
          first.medianBuchholz,
          _medianBuchholzSampleCount(first),
          second.medianBuchholz,
          _medianBuchholzSampleCount(second),
        ),
        'elo' => '${first.eloRating ?? '—'} : ${second.eloRating ?? '—'}',
        _ => '',
      };
      final criterion = switch (rule) {
        'points' => 'Matchpunkte pro gezählter Partie',
        'legDifference' => 'Leg-Differenz pro gespielter Partie',
        'legsFor' => 'Gewonnene Legs pro gespielter Partie',
        'buchholz' => 'Buchholz pro gezählter Partie',
        'medianBuchholz' => 'Median-Buchholz pro berücksichtigtem Gegner',
        'elo' => 'Elo-Snapshot',
        _ => rule,
      };
      return '$criterion entscheidet (${first.player.name} : '
          '${second.player.name}): $value.';
    }
    return 'Die aktiven, gruppenübergreifend vergleichbaren Tie-Breaker '
        'liefern keinen Unterschied.';
  }

  String explainDetailedAcrossGroups(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers,
  ) {
    final details = <String>[];
    for (final rule in tieBreakers) {
      final value = switch (rule) {
        'points' => _rateLabel(
          first.points,
          first.played + first.byes,
          second.points,
          second.played + second.byes,
        ),
        'legDifference' => _rateLabel(
          first.legDifference,
          first.played,
          second.legDifference,
          second.played,
        ),
        'legsFor' => _rateLabel(
          first.legsFor,
          first.played,
          second.legsFor,
          second.played,
        ),
        'buchholz' => _rateLabel(
          first.buchholz,
          first.played + first.byes,
          second.buchholz,
          second.played + second.byes,
        ),
        'medianBuchholz' => _rateLabel(
          first.medianBuchholz,
          _medianBuchholzSampleCount(first),
          second.medianBuchholz,
          _medianBuchholzSampleCount(second),
        ),
        'elo' => '${first.eloRating ?? '—'} : ${second.eloRating ?? '—'}',
        'headToHead' => 'nicht gruppenübergreifend anwendbar',
        _ => 'nicht verfügbar',
      };
      details.add('- ${_criterionName(rule)}: $value');
    }
    return [
      'Aktive Wertung (${first.player.name} : ${second.player.name}):',
      if (details.isEmpty) '- Keine aktiven Tie-Breaker.',
      ...details,
      'Entscheidung: ${explainAcrossGroups(first, second, tieBreakers)}',
    ].join('\n');
  }

  String _criterionName(String rule) => switch (rule) {
    'points' => 'Matchpunkte',
    'legDifference' => 'Leg-Differenz',
    'legsFor' => 'Gewonnene Legs',
    'elo' => 'Elo-Snapshot',
    'buchholz' => 'Buchholz',
    'medianBuchholz' => 'Median-Buchholz',
    'headToHead' => 'Direkter Vergleich',
    _ => rule,
  };

  int compare(
    PlayerStanding first,
    PlayerStanding second,
    List<String> tieBreakers, {
    List<GroupMatch> matches = const [],
    TournamentGroup? group,
    List<PlayerStanding> standings = const [],
    int? beforeRound,
    bool includeDeciders = true,
  }) {
    for (var index = 0; index < tieBreakers.length; index++) {
      final rule = tieBreakers[index];
      final comparison = switch (rule) {
        'points' => second.points.compareTo(first.points),
        'legDifference' => second.legDifference.compareTo(first.legDifference),
        'legsFor' => second.legsFor.compareTo(first.legsFor),
        'elo' when first.eloRating != null && second.eloRating != null =>
          second.eloRating!.compareTo(first.eloRating!),
        'headToHead' => _compareHeadToHead(
          first,
          second,
          matches,
          _headToHeadCohort(
            first,
            second,
            tieBreakers.take(index).toList(),
            matches: matches,
            group: group,
            standings: standings,
            beforeRound: beforeRound,
          ),
        ),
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
    return includeDeciders ? _compareDecider(first, second, matches) : 0;
  }

  int _compareRate(
    int firstValue,
    int firstGames,
    int secondValue,
    int secondGames,
  ) {
    if (firstGames <= 0 || secondGames <= 0) return 0;
    final firstDenominator = firstGames;
    final secondDenominator = secondGames;
    return (secondValue * firstDenominator).compareTo(
      firstValue * secondDenominator,
    );
  }

  String _rateLabel(
    int firstValue,
    int firstGames,
    int secondValue,
    int secondGames,
  ) {
    if (firstGames <= 0 || secondGames <= 0) return 'nicht verfügbar';
    final firstDenominator = firstGames;
    final secondDenominator = secondGames;
    return '$firstValue/$firstDenominator : $secondValue/$secondDenominator';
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
  }) {
    final includedMatches = group.matches.where(
      (match) => beforeRound == null || match.round < beforeRound,
    );
    final opponentScores = <int>[];
    var byes = 0;
    for (final match in includedMatches) {
      if (match.isAnnulled || match.withdrawalIgnored) continue;
      if (match.allowsBye && !match.hasPlayers && match.winner == player) {
        byes++;
        continue;
      }
      if (!match.countsForStatistics ||
          !match.hasPlayers ||
          !match.hasResult ||
          (match.homePlayer != player && match.awayPlayer != player)) {
        continue;
      }
      final opponent = match.homePlayer == player
          ? match.awayPlayer
          : match.homePlayer;
      opponentScores.add(pointsByPlayer[opponent] ?? 0);
    }

    // A bye's virtual opponent has the recipient's score excluding points
    // awarded for byes, so the bye itself does not inflate Buchholz.
    final virtualOpponentScore = ((pointsByPlayer[player] ?? 0) - byes * 3)
        .clamp(0, 1 << 31)
        .toInt();
    opponentScores.addAll(List.filled(byes, virtualOpponentScore));
    return opponentScores;
  }

  int _compareHeadToHead(
    PlayerStanding first,
    PlayerStanding second,
    List<GroupMatch> matches,
    List<PlayerStanding> cohort,
  ) {
    if (!_hasCompleteHeadToHead(cohort, matches)) return 0;
    final firstScore = _headToHeadScore(first.player, cohort, matches);
    final secondScore = _headToHeadScore(second.player, cohort, matches);
    final points = secondScore.points.compareTo(firstScore.points);
    if (points != 0) return points;
    final difference = secondScore.legDifference.compareTo(
      firstScore.legDifference,
    );
    if (difference != 0) return difference;
    return secondScore.legsFor.compareTo(firstScore.legsFor);
  }

  String _headToHeadExplanation(
    PlayerStanding first,
    PlayerStanding second,
    List<String> precedingRules,
    List<GroupMatch> matches,
    TournamentGroup? group,
    List<PlayerStanding> standings,
  ) {
    final cohort = _headToHeadCohort(
      first,
      second,
      precedingRules,
      matches: matches,
      group: group,
      standings: standings,
      beforeRound: null,
    );
    if (!_hasCompleteHeadToHead(cohort, matches)) {
      return 'nicht angewendet: unvollständige Mini-Tabelle';
    }
    final firstScore = _headToHeadScore(first.player, cohort, matches);
    final secondScore = _headToHeadScore(second.player, cohort, matches);
    return 'Mini-Tabelle: ${firstScore.points} : ${secondScore.points} '
        'Punkte, ${firstScore.legDifference} : ${secondScore.legDifference} '
        'Leg-Differenz, ${firstScore.legsFor} : ${secondScore.legsFor} '
        'gewonnene Legs';
  }

  List<PlayerStanding> _headToHeadCohort(
    PlayerStanding first,
    PlayerStanding second,
    List<String> precedingRules, {
    required List<GroupMatch> matches,
    required TournamentGroup? group,
    required List<PlayerStanding> standings,
    required int? beforeRound,
  }) {
    final candidates = standings.isEmpty ? [first, second] : standings;
    return candidates.where((candidate) {
      if (candidate == first || candidate == second) return true;
      return precedingRules.every(
        (rule) =>
            compare(
              first,
              candidate,
              [rule],
              matches: matches,
              group: group,
              standings: candidates,
              beforeRound: beforeRound,
              includeDeciders: false,
            ) ==
            0,
      );
    }).toList();
  }

  bool _hasCompleteHeadToHead(
    List<PlayerStanding> cohort,
    List<GroupMatch> matches,
  ) {
    if (cohort.length < 2) return false;
    for (var first = 0; first < cohort.length; first++) {
      for (var second = first + 1; second < cohort.length; second++) {
        final firstPlayer = cohort[first].player;
        final secondPlayer = cohort[second].player;
        final hasEncounter = matches.any(
          (match) =>
              match.countsForStatistics &&
              !match.isDecider &&
              match.hasResult &&
              ((match.homePlayer == firstPlayer &&
                      match.awayPlayer == secondPlayer) ||
                  (match.homePlayer == secondPlayer &&
                      match.awayPlayer == firstPlayer)),
        );
        if (!hasEncounter) return false;
      }
    }
    return true;
  }

  ({int points, int legDifference, int legsFor}) _headToHeadScore(
    TournamentPlayer player,
    List<PlayerStanding> cohort,
    List<GroupMatch> matches,
  ) {
    final cohortPlayers = cohort.map((standing) => standing.player).toSet();
    var points = 0;
    var legsFor = 0;
    var legsAgainst = 0;
    for (final match in matches) {
      if (!match.countsForStatistics ||
          match.isDecider ||
          !match.hasResult ||
          match.homePlayer == null ||
          match.awayPlayer == null ||
          !cohortPlayers.contains(match.homePlayer) ||
          !cohortPlayers.contains(match.awayPlayer) ||
          (match.homePlayer != player && match.awayPlayer != player)) {
        continue;
      }
      final isHome = match.homePlayer == player;
      final forLegs = (isHome ? match.homeLegs : match.awayLegs) ?? 0;
      final againstLegs = (isHome ? match.awayLegs : match.homeLegs) ?? 0;
      legsFor += forLegs;
      legsAgainst += againstLegs;
      points += match.winner == player
          ? 3
          : match.winner == null
          ? 1
          : 0;
    }
    return (
      points: points,
      legDifference: legsFor - legsAgainst,
      legsFor: legsFor,
    );
  }

  int _compareDecider(
    PlayerStanding first,
    PlayerStanding second,
    List<GroupMatch> matches,
  ) {
    final completed = matches
        .where(
          (match) =>
              match.isDecider &&
              match.hasResult &&
              _deciderParticipants(match).any(
                (player) =>
                    player.tournamentIdentity ==
                    first.player.tournamentIdentity,
              ) &&
              _deciderParticipants(match).any(
                (player) =>
                    player.tournamentIdentity ==
                    second.player.tournamentIdentity,
              ),
        )
        .toList();
    if (completed.isEmpty) return 0;

    var firstPoints = 0;
    var secondPoints = 0;
    var firstLegsFor = 0;
    var secondLegsFor = 0;
    var firstLegsAgainst = 0;
    var secondLegsAgainst = 0;
    for (final match in completed) {
      final participants = _deciderParticipants(match);
      final firstIsPlaying = participants.any(
        (player) =>
            player.tournamentIdentity == first.player.tournamentIdentity,
      );
      final secondIsPlaying = participants.any(
        (player) =>
            player.tournamentIdentity == second.player.tournamentIdentity,
      );
      if (!firstIsPlaying && !secondIsPlaying) continue;
      final homeLegs = match.homeLegs ?? 0;
      final awayLegs = match.awayLegs ?? 0;
      final homeIsFirst =
          match.homePlayer?.tournamentIdentity ==
          first.player.tournamentIdentity;
      final homeIsSecond =
          match.homePlayer?.tournamentIdentity ==
          second.player.tournamentIdentity;
      final awayIsFirst =
          match.awayPlayer?.tournamentIdentity ==
          first.player.tournamentIdentity;
      final awayIsSecond =
          match.awayPlayer?.tournamentIdentity ==
          second.player.tournamentIdentity;
      if (homeIsFirst || awayIsFirst) {
        firstLegsFor += homeIsFirst ? homeLegs : awayLegs;
        firstLegsAgainst += homeIsFirst ? awayLegs : homeLegs;
      }
      if (homeIsSecond || awayIsSecond) {
        secondLegsFor += homeIsSecond ? homeLegs : awayLegs;
        secondLegsAgainst += homeIsSecond ? awayLegs : homeLegs;
      }
      if (firstIsPlaying) {
        firstPoints +=
            match.winner?.tournamentIdentity == first.player.tournamentIdentity
            ? 3
            : match.winner == null
            ? 1
            : 0;
      }
      if (secondIsPlaying) {
        secondPoints +=
            match.winner?.tournamentIdentity == second.player.tournamentIdentity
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

  List<TournamentPlayer> _deciderParticipants(GroupMatch match) =>
      match.players.isNotEmpty
      ? match.players
      : [
          if (match.homePlayer != null) match.homePlayer!,
          if (match.awayPlayer != null) match.awayPlayer!,
        ];
}
