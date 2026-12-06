import '../domain/tournament_models.dart';
import '../domain/tournament_planning_parameters.dart';

String? tournamentPlanningParameterSummary(CreatedTournament tournament) {
  final saved = tournament.planningParameterSnapshot;
  if (saved == null || saved.isEmpty) return null;
  final parameters = TournamentPlanningParameters.fromJson(saved);
  return 'Zeitannahmen: 301 DO ${parameters.minutes301DoubleOut} min/Leg · '
      '501 DO ${parameters.minutes501DoubleOut} min/Leg · '
      '301 SO ${parameters.minutes301SingleOut} min/Leg · '
      '501 SO ${parameters.minutes501SingleOut} min/Leg · '
      'sonstige ${parameters.fallbackOtherMinutes} min/Leg · '
      'Board-Leerstand: ${parameters.boardIdleMinutes} min je Wechsel';
}
