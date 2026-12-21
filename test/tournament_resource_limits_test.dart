import 'package:dart_tournament_manager/features/tournaments/domain/engines/tournament_resource_limits.dart';
import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('limits planned matches across all tournament phases', () {
    final atLimit = _tournament([
      for (var index = 0; index < 10; index++)
        _knockoutStage(500, name: 'Phase $index'),
    ]);
    final overLimit = _tournament([
      for (var index = 0; index < 11; index++)
        _knockoutStage(500, name: 'Phase $index'),
    ]);

    expect(TournamentResourceLimits.violation(atLimit), isNull);
    expect(TournamentResourceLimits.violation(overLimit), contains('5000'));
  });

  test('reserves capacity for configured phases not materialized yet', () {
    final tournament =
        _tournament([
            for (var index = 0; index < 8; index++)
              _knockoutStage(500, name: 'Phase $index'),
          ])
          ..stages.addAll(
            List.generate(
              10,
              (index) => TournamentStage(name: 'Phase $index', type: 'groups'),
            ),
          );

    expect(TournamentResourceLimits.violation(tournament), isNull);

    tournament.stages.add(
      const TournamentStage(name: 'Noch offen 3', type: 'groups'),
    );
    expect(TournamentResourceLimits.violation(tournament), contains('5000'));
  });

  test('reserves tournament capacity for dynamic Kratzer matches', () {
    final tournament = _tournament([
      _knockoutStage(10, name: 'Kratzer', isKratzer: true),
      for (var index = 0; index < 9; index++)
        _knockoutStage(500, name: 'Phase $index'),
    ]);

    expect(TournamentResourceLimits.violation(tournament), isNull);

    final overLimit = _tournament([
      _knockoutStage(10, name: 'Kratzer', isKratzer: true),
      for (var index = 0; index < 10; index++)
        _knockoutStage(500, name: 'Phase $index'),
    ]);
    expect(TournamentResourceLimits.violation(overLimit), contains('5000'));
  });

  test('counts all groups together toward a phase limit', () {
    final tournament = _tournament([
      GroupTournamentRunStage(
        name: 'Gruppenphase',
        groupPlayType: 'round_robin',
        groups: [
          for (var index = 0; index < 2; index++)
            TournamentGroup(
              name: 'Gruppe $index',
              playType: 'round_robin',
              players: const [],
              matches: List.generate(251, (match) => GroupMatch(round: match)),
            ),
        ],
        qualificationPlan: null,
        tieBreakers: const [],
      ),
    ]);

    expect(TournamentResourceLimits.violation(tournament), contains('500'));
  });

  test('limits participants independently of the match count', () {
    final tournament = _tournament(
      const [],
      players: List.generate(
        501,
        (index) => TournamentPlayer(
          participantId: 'player-$index',
          name: 'Player $index',
          isGenerated: false,
        ),
      ),
    );

    expect(
      TournamentResourceLimits.violation(tournament),
      contains('500 Teilnehmer'),
    );
  });
}

CreatedTournament _tournament(
  List<TournamentRunStage> runStages, {
  List<TournamentPlayer> players = const [],
}) {
  return CreatedTournament(
    name: 'Resource test',
    players: players,
    stages: const [],
    runStages: runStages,
  );
}

KnockoutTournamentRunStage _knockoutStage(
  int matches, {
  required String name,
  bool isKratzer = false,
}) {
  return KnockoutTournamentRunStage(
    name: name,
    rounds: [List.generate(matches, (index) => GroupMatch(round: index + 1))],
    isKratzer: isKratzer,
    eliminationLossLimit: isKratzer ? 3 : 1,
  );
}
