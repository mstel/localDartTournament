import '../tournament_models.dart';

class TournamentResourceLimits {
  const TournamentResourceLimits._();

  static const maximumParticipants = 500;
  static const maximumMatchesPerPhase = 500;
  static const maximumMatchesPerTournament = 5000;

  static String? violation(CreatedTournament tournament) {
    final participantIds = <String>{};
    void addPlayers(Iterable<TournamentPlayer> players) {
      participantIds.addAll(players.map((player) => player.tournamentIdentity));
    }

    addPlayers(tournament.players);
    var plannedMatches = tournament.leagueMatch?.games.length ?? 0;
    if (plannedMatches > maximumMatchesPerPhase) {
      return 'Ein Turnier darf höchstens $maximumMatchesPerPhase '
          'Ligaspiele enthalten.';
    }

    for (var index = 0; index < tournament.runStages.length; index++) {
      final stage = tournament.runStages[index];
      final matches = <GroupMatch>{};
      if (stage is GroupTournamentRunStage) {
        for (final group in stage.groups) {
          addPlayers(group.players);
          matches
            ..addAll(group.matches)
            ..addAll(group.knockoutRounds.expand((round) => round))
            ..addAll(group.placementMatches);
        }
      } else if (stage is KnockoutTournamentRunStage) {
        addPlayers(stage.participants);
        addPlayers(stage.qualificationPlayoffQualifiedPlayers);
        matches.addAll(stage.matches);
      } else {
        return 'Unbekannter Phasentyp im Turnier "${tournament.name}".';
      }

      for (final match in matches) {
        addPlayers([
          ...match.players,
          ...match.scratchEligiblePlayers,
          if (match.homePlayer != null) match.homePlayer!,
          if (match.awayPlayer != null) match.awayPlayer!,
        ]);
      }
      if (matches.length > maximumMatchesPerPhase) {
        return 'Turnier "${tournament.name}", Phase "${stage.name}" '
            'überschreitet die Grenze von $maximumMatchesPerPhase '
            'Begegnungen.';
      }

      var phaseBudget = matches.length;
      if (!tournament.completedStageIndexes.contains(index)) {
        final stageSettings = index < tournament.stages.length
            ? tournament.stages[index]
            : null;
        if (stage is KnockoutTournamentRunStage && stage.isKratzer) {
          phaseBudget = maximumMatchesPerPhase;
        } else if (stage is GroupTournamentRunStage &&
            (stage.allowTieBreakDeciders ||
                stageSettings?.allowGroupTieBreakDeciders == true)) {
          phaseBudget = maximumMatchesPerPhase;
        } else if (stage is KnockoutTournamentRunStage &&
            stage.eliminationLossLimit == 2 &&
            !stage.finalEndsTournament) {
          if (phaseBudget < maximumMatchesPerPhase) phaseBudget++;
        }
      }
      plannedMatches += phaseBudget;
    }

    for (
      var index = tournament.runStages.length;
      index < tournament.stages.length;
      index++
    ) {
      if (!tournament.completedStageIndexes.contains(index)) {
        plannedMatches += maximumMatchesPerPhase;
      }
    }

    if (participantIds.length > maximumParticipants) {
      return 'Ein Turnier darf höchstens $maximumParticipants '
          'Teilnehmer enthalten.';
    }
    if (plannedMatches > maximumMatchesPerTournament) {
      return 'Turnier "${tournament.name}" überschreitet die geplante '
          'Gesamtgrenze von $maximumMatchesPerTournament Begegnungen '
          'einschließlich noch möglicher dynamischer Spiele.';
    }
    return null;
  }
}
