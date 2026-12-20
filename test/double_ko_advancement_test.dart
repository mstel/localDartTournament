import 'package:dart_tournament_manager/features/tournaments/domain/tournament_models.dart';
import 'package:dart_tournament_manager/tournament_workspace.dart'
    show ProductionTournamentRuntime;
import 'package:flutter_test/flutter_test.dart';

void main() {
  ({ProductionTournamentRuntime runtime, TournamentRunStage stage})
  buildEightPlayerBracket() {
    final players = [
      for (var index = 1; index <= 8; index++)
        TournamentPlayer.generated(index).copyWith(name: 'Spieler $index'),
    ];
    final stage = TournamentStage(
      name: 'Double KO',
      type: 'double_knockout',
      knockoutParticipantCount: 8,
    );
    final tournament = CreatedTournament(
      name: 'Double KO Ablauf',
      players: players,
      stages: [stage],
      runStages: [],
    );
    final runtime = ProductionTournamentRuntime(tournament);
    final runStage = runtime.build(stage, players);
    tournament.runStages.add(runStage);
    runtime.activate(0);
    return (runtime: runtime, stage: runStage);
  }

  test('double KO does not prefill the next round before its source ended', () {
    final bracket = buildEightPlayerBracket();
    final all = bracket.runtime.matches(bracket.stage);
    final winners1 = all
        .where((match) => match.label == 'Winners Runde 1')
        .toList(growable: false);
    final winners2 = all
        .where((match) => match.label == 'Winners Runde 2')
        .toList(growable: false);
    final winners3 = all
        .where((match) => match.label == 'Winners Runde 3')
        .toList(growable: false);
    expect(winners1, hasLength(4));
    expect(winners2, hasLength(2));
    expect(winners3, hasLength(1));

    winners1.first
      ..homeLegs = 3
      ..awayLegs = 1;
    bracket.runtime.advance();

    expect(winners2.first.homePlayer, isNotNull);
    expect(winners2.first.awayPlayer, isNull);
    expect(winners3.first.homePlayer, isNull);
    expect(winners3.first.awayPlayer, isNull);
  });

  test('double KO advances the winner once both sources are decided', () {
    final bracket = buildEightPlayerBracket();
    final all = bracket.runtime.matches(bracket.stage);
    final winners1 = all
        .where((match) => match.label == 'Winners Runde 1')
        .toList(growable: false);
    final winners2 = all
        .where((match) => match.label == 'Winners Runde 2')
        .toList(growable: false);
    final winners3 = all
        .where((match) => match.label == 'Winners Runde 3')
        .toList(growable: false);

    winners1[0]
      ..homeLegs = 3
      ..awayLegs = 1;
    winners1[1]
      ..homeLegs = 1
      ..awayLegs = 3;
    bracket.runtime.advance();
    expect(winners2.first.homePlayer, winners1[0].winner);
    expect(winners2.first.awayPlayer, winners1[1].winner);
    expect(winners3.first.homePlayer, isNull);

    winners2.first
      ..homeLegs = 3
      ..awayLegs = 2;
    bracket.runtime.advance();
    expect(winners3.first.homePlayer, winners2.first.winner);
  });
}
