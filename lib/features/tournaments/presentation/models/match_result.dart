import '../../../statistics/domain/best_performance.dart';
import '../../domain/tournament_models.dart';

class MatchResult {
  const MatchResult({
    required this.homeLegs,
    required this.awayLegs,
    this.isAnnulled = false,
    this.homeSets,
    this.awaySets,
    this.bestPerformances = const [],
    this.scratchedPlayer,
    this.kratzerBonusLives = const [],
    this.kratzerLifeChanges = const [],
    this.outcome = MatchOutcome.regular,
    this.outcomeWinnerParticipantId,
    this.outcomeReason,
  });

  const MatchResult.annulled({this.bestPerformances = const []})
    : homeLegs = null,
      homeSets = null,
      awaySets = null,
      awayLegs = null,
      isAnnulled = true,
      scratchedPlayer = null,
      kratzerBonusLives = const [],
      kratzerLifeChanges = const [],
      outcome = MatchOutcome.voided,
      outcomeWinnerParticipantId = null,
      outcomeReason = null;

  const MatchResult.cleared({this.bestPerformances = const []})
    : homeLegs = null,
      homeSets = null,
      awaySets = null,
      awayLegs = null,
      isAnnulled = false,
      scratchedPlayer = null,
      kratzerBonusLives = const [],
      kratzerLifeChanges = const [],
      outcome = MatchOutcome.regular,
      outcomeWinnerParticipantId = null,
      outcomeReason = null;

  const MatchResult.kratzer(
    this.scratchedPlayer, {
    this.kratzerBonusLives = const [],
    this.kratzerLifeChanges = const [],
  }) : homeLegs = null,
       awayLegs = null,
       homeSets = null,
       awaySets = null,
       isAnnulled = false,
       bestPerformances = const [],
       outcome = MatchOutcome.regular,
       outcomeWinnerParticipantId = null,
       outcomeReason = null;

  const MatchResult.outcomeStatus({
    required this.outcome,
    this.outcomeWinnerParticipantId,
    this.outcomeReason,
    this.bestPerformances = const [],
  }) : homeLegs = null,
       awayLegs = null,
       homeSets = null,
       awaySets = null,
       isAnnulled = false,
       scratchedPlayer = null,
       kratzerBonusLives = const [],
       kratzerLifeChanges = const [];

  final int? homeLegs;
  final int? awayLegs;
  final int? homeSets;
  final int? awaySets;
  final bool isAnnulled;
  final List<BestPerformance> bestPerformances;
  final TournamentPlayer? scratchedPlayer;
  final List<KratzerBonusLife> kratzerBonusLives;
  final List<KratzerLifeChange> kratzerLifeChanges;
  final MatchOutcome outcome;
  final String? outcomeWinnerParticipantId;
  final String? outcomeReason;
}
