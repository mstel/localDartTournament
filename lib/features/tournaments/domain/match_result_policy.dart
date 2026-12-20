import 'set_result_validation.dart';
import 'tournament_models.dart';

/// Shared result rules used by the editor and the tournament runtime.
class MatchResultPolicy {
  const MatchResultPolicy._();

  static bool requiresWinner({
    required GroupMatch match,
    required TournamentRunStage stage,
  }) {
    if (match.isKratzer) return false;
    if (match.isDecider || stage is KnockoutTournamentRunStage) return true;
    if (stage is GroupTournamentRunStage) {
      const knockoutTypes = {
        'mini_knockout',
        'double_knockout',
        'triple_knockout',
      };
      return stage.groups.any(
        (group) =>
            knockoutTypes.contains(group.playType) &&
            group.matches.any((candidate) => identical(candidate, match)),
      );
    }
    return false;
  }

  static String? validateLegResult({
    required TournamentGameFormat format,
    required int homeLegs,
    required int awayLegs,
    required bool winnerRequired,
  }) {
    if (!isValidLegResult(format, homeLegs: homeLegs, awayLegs: awayLegs)) {
      return 'Das Ergebnis muss zum Spielformat passen.';
    }
    if (winnerRequired && homeLegs == awayLegs) {
      return 'Dieses Spiel benötigt einen Sieger.';
    }
    return null;
  }

  static String? validateOutcome({
    required MatchOutcome outcome,
    required String? winnerParticipantId,
    String? outcomeReason,
    required GroupMatch match,
    required bool winnerRequired,
  }) {
    if (outcome == MatchOutcome.sharedDecider &&
        (!match.isDecider ||
            match.players.length < 2 ||
            match.players.length > 4)) {
      return 'Ein gemeinsames Stechen benötigt 2–4 Teilnehmende.';
    }
    if (outcome == MatchOutcome.disqualified &&
        outcomeReason != null &&
        outcomeReason.trim().isEmpty) {
      return 'Bitte bei einer Disqualifikation einen Grund angeben.';
    }
    if (outcome == MatchOutcome.walkover ||
        outcome == MatchOutcome.forfeit ||
        outcome == MatchOutcome.disqualified ||
        outcome == MatchOutcome.sharedDecider) {
      if (winnerParticipantId == null ||
          (winnerParticipantId != match.homePlayer?.tournamentIdentity &&
              winnerParticipantId != match.awayPlayer?.tournamentIdentity &&
              !match.players.any(
                (player) => player.tournamentIdentity == winnerParticipantId,
              ))) {
        return 'Administrative Ergebnisse und gemeinsame Stechen benötigen einen eindeutigen Matchsieger.';
      }
    } else if (winnerParticipantId != null) {
      return 'Diese Abschlussart darf keinen extern bestimmten Sieger haben.';
    }
    if (winnerRequired && outcome == MatchOutcome.voided) {
      return 'Ein KO-Spiel muss wiederholt oder mit einem Sieger abgeschlossen werden.';
    }
    return null;
  }

  /// Validates a completed match before it enters or remains in runtime state.
  static String? validateCompletedMatch({
    required GroupMatch match,
    TournamentGameFormat? format,
    required bool winnerRequired,
  }) {
    if (match.isKratzer || match.isAnnulled) return null;
    final outcomeError = validateOutcome(
      outcome: match.matchOutcome,
      winnerParticipantId: match.outcomeWinnerParticipantId,
      outcomeReason: match.outcomeReason,
      match: match,
      winnerRequired: winnerRequired,
    );
    if (outcomeError != null) return outcomeError;
    if (match.matchOutcome == MatchOutcome.abandoned ||
        match.matchOutcome == MatchOutcome.voided) {
      return null;
    }
    if (match.matchOutcome == MatchOutcome.walkover ||
        match.matchOutcome == MatchOutcome.forfeit ||
        match.matchOutcome == MatchOutcome.disqualified ||
        match.matchOutcome == MatchOutcome.sharedDecider) {
      if (match.hasScore) {
        return 'Administrative Siege dürfen keine gespielten Legs enthalten.';
      }
      return null;
    }
    if (!match.hasScore) return null;
    if (winnerRequired && match.winner == null) {
      return 'Dieses Spiel benötigt einen Sieger.';
    }
    if (format == null) return null;
    return validateResult(
      format: format,
      homeLegs: match.homeLegs!,
      awayLegs: match.awayLegs!,
      homeSets: match.homeSets,
      awaySets: match.awaySets,
      winnerRequired: winnerRequired,
    );
  }

  static String? validateResult({
    required TournamentGameFormat format,
    required int homeLegs,
    required int awayLegs,
    required int? homeSets,
    required int? awaySets,
    required bool winnerRequired,
  }) {
    if (format.bestOfSets == 1) {
      return validateLegResult(
        format: format,
        homeLegs: homeLegs,
        awayLegs: awayLegs,
        winnerRequired: winnerRequired,
      );
    }
    if (homeSets == null || awaySets == null) {
      return 'Das Set-Ergebnis fehlt.';
    }
    if (!isValidSetResult(
      format,
      homeSets: homeSets,
      awaySets: awaySets,
      homeLegs: homeLegs,
      awayLegs: awayLegs,
    )) {
      return 'Das Set- und Leg-Ergebnis muss zum Spielformat passen.';
    }
    if (winnerRequired && homeSets == awaySets) {
      return 'Dieses Spiel benötigt einen Sieger.';
    }
    return null;
  }
}
